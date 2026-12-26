import SwiftUI
import WidgetKit
import UserNotifications
import AppIntents
import StopCore

// Everything the app hands outside itself after a change: the Lock Screen widget's figures, the figure file for
// Walk Through's Board, and the evening reminder. Nothing here fails silently: problems show in Settings.

@MainActor
final class OutsideState: ObservableObject {
    static let shared = OutsideState()
    @Published var walkLine = "Not checked yet."
    @Published var walkOK = true
    @Published var remindersDenied = false
    /// A problem worth a line on Today (PARAGON did not open, …); nil = none.
    @Published var problem: String?
}

@MainActor
enum Outside {
    static var problem: String? {
        get { OutsideState.shared.problem }
        set { OutsideState.shared.problem = newValue }
    }

    static let walkContainer = "iCloud.com.schabbauer.AMSWalkThrough"
    private static var lastWidget: WidgetSnapshot?
    private static let keychainQueue = DispatchQueue(label: "com.schabbauer.AMSStopComplaining.widget", qos: .utility)
    private static var lastGlance: (figure: String, line: String, done: Bool, day: String)?

    static func refresh(_ store: Store) {
        PhotoFiles.folder = store.photosURL
        guard !store.isTestRun else { return }
        let p = Rules.progress(store.data)
        // 1. Lock Screen: only when something changed. Stored in the keychain off the screen's thread, in order.
        let snap = WidgetSnapshot(data: store.data, progress: p)
        if snap != lastWidget {
            lastWidget = snap
            keychainQueue.async {
                let ok = SnapshotKeychain.write(snap)
                Task { @MainActor in
                    if ok { WidgetCenter.shared.reloadAllTimelines() } else if lastWidget == snap { lastWidget = nil }   // tried again at the next change
                }
            }
        }
        // 2. Walk Through's figure, written into Walk Through's own iCloud folder (once per change, and daily).
        if store.fileState == .ready, store.hasReadSharedFile, p.started {
            writeWalkGlance(p, eveningDone: store.data.evening(Day.today).map { !$0.isEmpty } ?? false)
        }
        // 3. The evening reminder.
        Reminders.plan(store.data.settings)
    }

    private static func writeWalkGlance(_ p: Rules.Progress, eveningDone: Bool) {
        let key = (figure: p.started ? "\(p.countByDate)" : "-", line: "\(p.day) \(p.longest)", done: eveningDone, day: Day.today)
        if let l = lastGlance, l == key { return }
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            guard let root = fm.url(forUbiquityContainerIdentifier: walkContainer) else {
                await MainActor.run {
                    OutsideState.shared.walkOK = true
                    OutsideState.shared.walkLine = "Walk Through's iCloud folder is not reachable from here yet, so its Board shows no figure. Opening this app from Walk Through works."
                }
                return
            }
            let dir = root.appendingPathComponent("Documents/Glance")
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(WalkGlance.fileName)
            let glance = await WalkGlance(progress: p, eveningDone: eveningDone)
            var failed: String?
            var err: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &err) { u in
                do { try JSONEncoder.app.encode(glance).write(to: u, options: .atomic) } catch { failed = error.localizedDescription }
            }
            let problem = failed ?? err?.localizedDescription
            await MainActor.run {
                if let problem {
                    OutsideState.shared.walkOK = false
                    OutsideState.shared.walkLine = "Could not hand Walk Through today's figure: \(problem)"
                } else {
                    lastGlance = key
                    OutsideState.shared.walkOK = true
                    OutsideState.shared.walkLine = "Walk Through's Board shows \"\(glance.figure)\" (handed over \(Date().formatted(date: .omitted, time: .shortened)))."
                }
            }
        }
    }
}

/// The evening reminder: one a day at the chosen time. A tap opens the evening check.
@MainActor
enum Reminders {
    nonisolated static let id = "evening-check"
    private static let queue = DispatchQueue(label: "com.schabbauer.AMSStopComplaining.reminder", qos: .utility)
    private static var planned: String?
    private static var newest: Settings?

    static func ask() {
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            OutsideState.shared.remindersDenied = !granted
            // iOS takes no reminder before it is allowed: plan it now, not at the next start.
            if granted, let newest { planned = nil; plan(newest) }
        }
    }

    static func plan(_ s: Settings) {
        let key = "\(s.started)-\(s.eveningOn)-\(s.eveningHour):\(s.eveningMinute)"
        newest = s
        guard key != planned else { return }
        planned = key
        let on = s.started && s.eveningOn, hour = s.eveningHour, minute = s.eveningMinute
        // 🚨 Never on the screen's thread: removing a planned reminder WAITS for iOS's notification service, and
        // the app stood still at the start for as long as that service was slow (seen 26 Dec 2026).
        // One at a time, in order, so the newest setting always holds.
        queue.async {
            let center = UNUserNotificationCenter.current()
            guard on else { center.removePendingNotificationRequests(withIdentifiers: [id]); return }
            center.getNotificationSettings { settings in
                let status = settings.authorizationStatus
                Task { @MainActor in
                    OutsideState.shared.remindersDenied = status == .denied
                    // Not allowed (yet): iOS did not take it, so the next look tries again.
                    if status == .denied || status == .notDetermined, planned == key { planned = nil }
                }
            }
            let c = UNMutableNotificationContent()
            c.title = "Evening check"
            c.body = "What went well today?"
            c.sound = .default
            c.userInfo = ["link": Route.evening.url.absoluteString]
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute), repeats: true)
            // The same id: iOS replaces the reminder planned before.
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
        }
    }
}

/// A tap on the reminder opens the evening check.
/// 🚨 Keep the forms WITH a completion handler. The `async` forms call iOS's completion block from a background
/// thread, and UIKit stops the app for that ("Crash at startup", 0.1 and 0.3.1, iOS 27: a tap on the reminder
/// crashed the app while it was opening). Here the answer is always given on the screen's thread.
final class ReminderTaps: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ReminderTaps()
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let day = Day.ofReminder(delivered: response.notification.date, now: Date())
        DispatchQueue.main.async {
            Router.shared.eveningDay = day
            Router.shared.go(.evening)
            completionHandler()
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async { completionHandler([.banner, .sound]) }
    }
}

/// Siri and Shortcuts: "I complained in Stop Complaining".
struct StopShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ComplainedIntent(), phrases: ["I complained in \(.applicationName)", "Switch my band in \(.applicationName)"],
                    shortTitle: "I complained", systemImageName: "exclamationmark.bubble.fill")
        AppShortcut(intent: CaughtIntent(), phrases: ["Caught it in \(.applicationName)"],
                    shortTitle: "Caught it in time", systemImageName: "hand.raised.fill")
        AppShortcut(intent: EveningIntent(), phrases: ["Evening check in \(.applicationName)"],
                    shortTitle: "Evening check", systemImageName: "moon.stars.fill")
    }
}
