import Foundation

// Why a start was slow, written down. 0.1 froze at start on the iPhone and nothing said why.
// Two small helpers, both off in tests:
//  • StartLog: three lines per start (how long iCloud took for each piece) and one line whenever something was slow.
//  • StallWatch: notices when the screen's thread stands still for more than 1.5 seconds, and what it was doing.
// Only times and plain words — never anything of the person's data. The log lives on this iPhone
// (Application Support/AMSStopComplaining/start-log.txt). Only when something was slow or wrong, a copy is put
// next to the shared file (Documents/Log/start <device>.txt), where it can be read on a Mac.

final class StartLog: @unchecked Sendable {
    static let shared = StartLog()
    private let queue = DispatchQueue(label: "com.schabbauer.AMSStopComplaining.log", qos: .utility)
    private let file = StoreFiles.localRoot().appendingPathComponent("start-log.txt")
    private let lock = NSLock()
    private var on = false
    private var device = "iPhone"
    private var home: URL?
    /// Something slow or wrong was written since the last copy went to iCloud. A calm start is kept on the iPhone only.
    private var notable = false
    private static let reachedScreen = "startReachedScreen"

    /// Called once at the start (not in tests). Says so when the start before this one never showed its screen.
    func begin(device: String) {
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?") + ")"
        let d = UserDefaults.standard
        let before = d.object(forKey: StartLog.reachedScreen) as? Bool
        d.set(false, forKey: StartLog.reachedScreen)
        lock.lock(); on = true; self.device = device; lock.unlock()
        if before == false { note("🚨 The start before this one never showed its first screen.", notable: true) }
        note("Start, version \(version).")
    }

    /// The first screen is drawn.
    func reachedScreen(after: TimeInterval) {
        guard isOn else { return }
        UserDefaults.standard.set(true, forKey: StartLog.reachedScreen)
        note(String(format: "First screen after %.2f s.", after))
    }

    /// The first look at the shared folder is in. `home` is the iCloud folder (nil when not in iCloud).
    func firstLook(_ times: [(String, TimeInterval)], state: String, after: TimeInterval, home: URL?) {
        guard isOn else { return }
        let parts = times.map { String(format: "%@ %.2f s", $0.0, $0.1) }.joined(separator: ", ")
        note(String(format: "iCloud answered after %.2f s (%@) — %@.", after, parts, state), notable: after > 1)
        lock.lock(); self.home = home; lock.unlock()
        share()
    }

    func note(_ text: String, notable: Bool = false) {
        if notable { lock.lock(); self.notable = true; lock.unlock() }
        // The iPhone's own clock time ("2026-12-25 07:28:03"), so a line can be matched to "it froze at half past seven".
        let line = Date().formatted(Date.VerbatimFormatStyle(format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)", timeZone: .current, calendar: Calendar(identifier: .gregorian))) + "  " + text
        guard isOn else { return }
        queue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            var lines = ((try? String(contentsOf: self.file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
            lines.append(line)
            try? lines.suffix(300).joined(separator: "\n").appending("\n").write(to: self.file, atomically: true, encoding: .utf8)
        }
    }

    /// Puts a copy of the log next to the shared file — only when something slow or wrong was written since the
    /// last time (so calm starts upload nothing and leave no "Log" folder).
    func share() {
        lock.lock(); let on = self.on, home = self.home, device = self.device, due = notable
        if on, home != nil { notable = false }
        lock.unlock()
        guard on, due, let home else { return }
        queue.async {
            guard let bytes = try? Data(contentsOf: self.file) else { return }
            let dir = home.appendingPathComponent("Log")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? bytes.write(to: dir.appendingPathComponent("start \(device).txt"), options: .atomic)
        }
    }

    private var isOn: Bool { lock.lock(); defer { lock.unlock() }; return on }
}

/// Notices when the screen's thread stands still. A timer on that thread leaves a mark twice a second; a second
/// timer in the background checks the mark is fresh. A stall is written down when it begins (the app may be stopped
/// by iOS before it ends) and when it ends.
final class StallWatch: @unchecked Sendable {
    static let shared = StallWatch()
    private let lock = NSLock()
    private var beat = ProcessInfo.processInfo.systemUptime
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var doing = ""
    private var stalledSince: TimeInterval?
    private var timer: DispatchSourceTimer?
    private var started = false

    @MainActor func start() {
        guard !started else { return }
        started = true
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.mark() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        let s = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        s.schedule(deadline: .now() + 0.5, repeating: 0.5, leeway: .milliseconds(100))
        s.setEventHandler { [weak self] in self?.check() }
        s.resume()
        timer = s
    }

    private func mark() { lock.lock(); beat = ProcessInfo.processInfo.systemUptime; lock.unlock() }

    /// Names what the screen's thread is doing during `work`, so a stall can say where it stood.
    @discardableResult @MainActor func during<T>(_ what: String, _ work: () throws -> T) rethrows -> T {
        lock.lock(); let before = doing; doing = what; lock.unlock()
        defer { lock.lock(); doing = before; lock.unlock() }
        return try work()
    }

    private func check() {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        // The whole app was asleep (in the background): not a stall. Start counting afresh.
        if now - lastTick > 2 { lastTick = now; beat = now; stalledSince = nil; lock.unlock(); return }
        lastTick = now
        let quiet = now - beat
        let what = doing.isEmpty ? "nothing of the app's own (drawing, or iOS)" : doing
        var line: String?
        var notable = false
        if quiet > 1.5, stalledSince == nil {
            stalledSince = beat
            line = String(format: "🚨 The screen has stood still for %.1f s — during: %@.", quiet, what)
            notable = true
        } else if quiet <= 1.5, let since = stalledSince {
            stalledSince = nil
            line = String(format: "The screen moved again after %.1f s.", now - since)
        }
        lock.unlock()
        if let line { StartLog.shared.note(line, notable: notable) }
    }
}
