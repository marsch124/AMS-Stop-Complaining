import SwiftUI
import StopCore
import UserNotifications

@main
struct StopApp: App {
    @StateObject private var store = Store()
    @StateObject private var router = Router.shared

    init() {
        UNUserNotificationCenter.current().delegate = ReminderTaps.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store).environmentObject(router)
                .modifier(TestLook())
        }
    }
}

/// `-look dark` / `-look light` force the look for pictures (simulators turn dark by themselves after sunset).
private struct TestLook: ViewModifier {
    private static let forced: ColorScheme? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-look"), i + 1 < a.count else { return nil }
        return a[i + 1] == "dark" ? .dark : a[i + 1] == "light" ? .light : nil
    }()
    func body(content: Content) -> some View { content.preferredColorScheme(TestLook.forced) }
}

/// Where a link, the Lock Screen button, the Action Button or a reminder wants to go. Handled once the data is ready.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var pending: Route?
    /// The date the tapped reminder came on (nil: today). A reminder tapped after midnight still asks about its own evening.
    var eveningDay: String?
    /// "I complained" / "Caught it in time" presses not saved yet, each with its moment. Kept on this iPhone
    /// (UserDefaults), so a press is never lost while the data is not ready or the app is stopped.
    @Published private(set) var presses: [Press] = Router.loadPresses()
    struct Press: Codable, Equatable { var route: String; var at: Date }
    private static let key = "waitingPresses"

    func go(_ r: Route) {
        if r == .complained || r == .caught {
            presses.append(Press(route: r.rawValue, at: Date.stamp))
            UserDefaults.standard.set(try? JSONEncoder().encode(presses), forKey: Router.key)
        }
        pending = r
    }
    /// Forgets the waiting presses — only after they are written to the data file (or the challenge is not started).
    func clearPresses() {
        presses = []
        UserDefaults.standard.removeObject(forKey: Router.key)
    }
    private static func loadPresses() -> [Press] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Press].self, from: $0) } ?? []
    }
}

/// Whether any sheet, dialog or full-screen page is open, asked of the windows themselves (cannot drift).
/// A press from outside never closes or covers one: it is saved, and a short notice says so.
@MainActor
enum OpenSheets {
    static var any: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
/// Marks a view as a sheet (kept as a label in the code; the check above needs nothing from it).
struct CountsAsSheet: ViewModifier {
    func body(content: Content) -> some View { content }
}
extension View {
    func countsAsSheet() -> some View { modifier(CountsAsSheet()) }
}

/// Four tabs: Today, History, What counts, Settings.
struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.scenePhase) private var phase
    @State private var tab = RootView.firstTab
    @State private var turnAround: Complaint?
    /// The day whose evening check is open (the day travels with the sheet, so it can never show another one).
    private struct EveningFor: Identifiable { let day: String; var id: String { day } }
    @State private var evening: EveningFor?
    @State private var eveningWaits = false
    @State private var toast: String?
    @State private var toastColour = Theme.caught

    /// `-tab history|counts|settings` opens on that tab (pictures and screen tests).
    private static let firstTab: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-tab"), i + 1 < a.count else { return "today" }
        return a[i + 1]
    }()

    var body: some View {
        Group {
            if !store.data.settings.started && store.fileState == .ready && !store.needsUpdate {
                FirstStartView()
            } else {
                tabs
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(toastColour, in: Capsule())
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("toast")
            }
        }
        .sheet(item: $turnAround) { c in TurnAroundSheet(complaint: c) }
        .sheet(item: $evening) { e in EveningSheet(day: e.day) }
        .onChange(of: router.pending) { _, _ in handlePending() }
        .onChange(of: store.fileState) { _, _ in handlePending() }
        .onChange(of: store.data.settings.started) { _, _ in handlePending() }
        .onAppear { handlePending(); demoSheet(); store.firstScreenShown() }
        .onOpenURL { url in if let r = Route(url: url) { router.go(r) } }
        .onChange(of: phase) { _, new in
            // Back in front: the day may have ended meanwhile (7 pm) — work the screens out again.
            if new == .active { store.objectWillChange.send(); store.cameToFront(); Outside.refresh(store) }
            else {
                store.flush()
                if new == .background { store.wentToBack() }
            }
        }
        // The shared folder is known a moment after the start: the photos can be found from then on.
        .onChange(of: store.place) { _, _ in Outside.refresh(store) }
        // Midnight with the app open: the evening card moves to the new date (and the "is done" line goes).
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            store.objectWillChange.send(); Outside.refresh(store)
        }
        // 7 pm with the app open: the day of the count ends — the ring, the figures and History move on.
        .task {
            // Short steps against the wall clock: a long sleep does not count the time the iPhone itself slept.
            var shown = DayClock.today()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if Task.isCancelled { return }
                let now = DayClock.today()
                if now != shown { shown = now; store.objectWillChange.send(); Outside.refresh(store) }
            }
        }
        // Every change (also one arriving from another device) renews the Lock Screen, Walk Through's figure and the reminder.
        .onChange(of: store.data) { _, _ in Outside.refresh(store) }
        .task { Outside.refresh(store) }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max.fill", value: "today") {
                TodayScreen(complained: complained, caught: caught, openEvening: { evening = EveningFor(day: Day.today) })
            }
            Tab("History", systemImage: "calendar", value: "history") { HistoryScreen() }
            Tab("What counts", systemImage: "quote.bubble.fill", value: "counts") {
                WhatCountsView(next: .complain(complained), asTab: true)
            }
            Tab("Settings", systemImage: "gearshape.fill", value: "settings") { SettingsScreen() }
        }
        .tint(tab == "history" ? Theme.history : tab == "counts" ? Theme.counts : tab == "settings" ? Theme.settings : Theme.band)
    }

    /// "I complained": the band switches at once; the sheet only adds what it was (Cancel takes it back).
    private func complained() {
        let c = Complaint()
        store.save(c, in: \.complaints)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        turnAround = c
    }

    /// A press from outside: saved with the moment it was pressed. "Turn it around" opens only when no other
    /// sheet is open (one being filled in is never closed); otherwise a notice says it is saved.
    private func savePresses() {
        let presses = Router.shared.presses
        guard !presses.isEmpty else { return }
        var lastComplaint: Complaint?
        for p in presses {
            if p.route == Route.complained.rawValue {
                let c = Complaint(at: p.at); store.save(c, in: \.complaints); lastComplaint = c
            } else {
                store.save(Catch(at: p.at), in: \.catches)
            }
        }
        store.flush()                 // on this iPhone at once, then the presses may go
        Router.shared.clearPresses()
        if let c = lastComplaint {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            if !OpenSheets.any { turnAround = c }
            else { show("Saved — band now on \(Rules.progress(store.data).wrist == .left ? "left" : "right") wrist", Theme.band) }
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            show("Caught it — \(Rules.progress(store.data).caughtToday) today")
        }
    }

    private func caught() {
        store.save(Catch(), in: \.catches)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let n = Rules.progress(store.data).caughtToday
        show("Caught it — \(n) today")
    }

    /// A short notice at the top. Green only for "caught it"; blue for the band; grey for anything else.
    private func show(_ text: String, _ colour: Color = Theme.caught) {
        toastColour = colour
        withAnimation { toast = text }
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); withAnimation { if toast == text { toast = nil } } }
    }

    /// Acts on a waiting link. With the challenge started on this iPhone (its own copy says so) at once — the same
    /// as a tap on the button inside the app, also while iCloud has not answered yet. Not started here: only
    /// once the shared file is ready (the start may still arrive from iCloud).
    private func handlePending() {
        guard !store.needsUpdate else { return }
        guard store.data.settings.started else {
            guard store.fileState == .ready else { return }
            // Pressed before the challenge started: nothing to switch yet. On a device that has not read the real
            // file yet, the presses wait (the start may still arrive from iCloud).
            if !router.presses.isEmpty, store.hasReadSharedFile { router.clearPresses(); show("Start first — then the band can switch", .gray) }
            router.pending = nil
            return
        }
        savePresses()
        guard let r = router.pending else { return }
        router.pending = nil
        // An open page is never pulled away from under the person.
        if OpenSheets.any {
            if evening != nil { router.eveningDay = nil; return }   // the evening check itself is open
            if r == .evening { show("Close this page to open the evening check", .gray); openEveningLater() }
            return
        }
        switch r {
        case .today, .complained, .caught: tab = "today"
        case .history: tab = "history"
        case .evening: openEvening()
        }
    }

    private func openEvening() {
        let day = router.eveningDay ?? Day.today
        router.eveningDay = nil
        tab = "today"; evening = EveningFor(day: day)
    }

    /// The reminder was tapped while a page was open (its notice can be hidden behind that page): the evening check
    /// opens by itself as soon as the page is closed. After 5 minutes it is let go.
    private func openEveningLater() {
        guard !eveningWaits else { return }
        eveningWaits = true
        Task {
            defer { eveningWaits = false }
            for _ in 0..<600 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if evening != nil { break }   // opened by hand meanwhile
                if !OpenSheets.any { openEvening(); return }
            }
            router.eveningDay = nil
        }
    }

    /// Pictures: `-sheet turn|evening` opens that sheet on the demo.
    private func demoSheet() {
        let a = ProcessInfo.processInfo.arguments
        guard Store.isDemo, let i = a.firstIndex(of: "-sheet"), i + 1 < a.count else { return }
        if a[i + 1] == "evening" { evening = EveningFor(day: Day.today) }
        if a[i + 1] == "counts" { tab = "counts" }
        if a[i + 1] == "turn" {
            var c = Complaint(kind: Kind.complaint.rawValue, better: "finish the report tonight, so tomorrow is free.")
            c.id = "c_picture"
            turnAround = c
        }
    }
}

/// The very first start: which wrist the band goes on, then Start.
struct FirstStartView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var wrist: Wrist = .left

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "circle.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.band)
                    .frame(maxWidth: .infinity).padding(.top, 30)
                Text("21 days without complaining").font(.title.bold()).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        rule("circle.circle.fill", Theme.band, "Wear a band on one wrist — or picture one here.")
                        rule(Theme.complaintSymbol, Theme.band, "Each time you complain out loud, switch it to the other wrist. The count starts again.")
                        rule("hand.raised.fill", Theme.caught, "Stopped yourself in time? That counts as a win and never resets.")
                        rule("calendar", Theme.history, "21 complaint-free days in a row, and complaining is no longer a habit.")
                    }
                    .padding(12)
                }
                PartHeading(text: "Your band starts on", colour: Theme.band)
                Picker("Your band starts on", selection: $wrist) {
                    Text("Left wrist").tag(Wrist.left)
                    Text("Right wrist").tag(Wrist.right)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("start-wrist")
                Button {
                    store.setFirstStart(day: DayClock.today(), wrist: wrist)
                    Reminders.ask()
                } label: { Label("Start today", systemImage: "play.fill") }
                .buttonStyle(MainButtonStyle(colour: Theme.band))
                .accessibilityIdentifier("start-button")
                Text("Only what you say out loud counts — thoughts don't. From the book A Complaint Free World by Will Bowen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(Theme.edge)
        }
        .background(Theme.page(scheme))
    }

    private func rule(_ symbol: String, _ colour: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 28)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}
