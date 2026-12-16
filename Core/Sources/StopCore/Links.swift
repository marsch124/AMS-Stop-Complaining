import Foundation

// Links in and out: what other apps (Walk Through, Shortcuts, the Lock Screen button) can open here,
// the line handed to PARAGON, and the small figure file left for Walk Through's Board.

/// `amsstop://<page>` — every link this app answers. An unknown page opens Today.
public enum Route: String, CaseIterable, Sendable {
    /// Today.
    case today
    /// "I complained": switches the band and opens "Turn it around".
    case complained
    /// "Caught it in time": counts one.
    case caught
    /// The evening check: "What went well today?"
    case evening
    /// History.
    case history

    public static let scheme = "amsstop"
    public var url: URL { URL(string: "\(Route.scheme)://\(rawValue)")! }
    /// nil = not our link; an unknown page = Today.
    public init?(url: URL) {
        guard url.scheme?.lowercased() == Route.scheme else { return nil }
        self = Route(rawValue: (url.host ?? "").lowercased()) ?? .today
    }
}

/// The evening line, sent to today's daily note in PARAGON as a note (not a task).
/// PARAGON's own capture link: `amspara://capture?text=…&target=today&note=1`.
public enum ParagonLink {
    public static func diaryText(wentWell: String, progress: Rules.Progress) -> String {
        let line = wentWell.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        let head = "Stop Complaining — day \(progress.count) of \(Rules.goal)"
        return line.isEmpty ? head : "\(head): \(line)"
    }
    public static func url(wentWell: String, progress: Rules.Progress) -> URL? {
        var c = URLComponents()
        c.scheme = "amspara"; c.host = "capture"
        c.queryItems = [URLQueryItem(name: "text", value: diaryText(wentWell: wentWell, progress: progress)),
                        URLQueryItem(name: "target", value: "today"), URLQueryItem(name: "note", value: "1")]
        return c.url
    }
}

/// The figure for Walk Through's Board, written to `Documents/Glance/complaints.json` in Walk Through's iCloud
/// container. Same contract as Walk Through's `GlanceFile` (tile, figure, line, bar, doneToday, updated).
public struct WalkGlance: Codable, Equatable {
    public static let tile = "complaints"
    public static let fileName = "complaints.json"
    public var tile: String
    public var figure: String
    public var line: String
    public var bar: Double
    /// The evening check of today is done: a Walk Through step with this tile ticks itself.
    public var doneToday: Bool
    public var updated: Date

    public init(progress: Rules.Progress, eveningDone: Bool, now: Date = .stamp) {
        tile = WalkGlance.tile
        figure = progress.started ? "\(progress.count) of \(Rules.goal)" : "Not started"
        line = progress.started ? "Longest run \(progress.longest) " + (progress.longest == 1 ? "day" : "days") : "Open to start"
        bar = progress.ring
        doneToday = eveningDone
        updated = now
    }
}

/// What the Lock Screen widget needs, kept small (it travels through the keychain). The widget works out the
/// count itself from these, so it stays right after midnight without the app opening.
public struct WidgetSnapshot: Codable, Equatable {
    public var started: Bool
    public var startDay: String
    /// The day of the newest complaint; empty = none.
    public var lastComplaintDay: String
    public var longest: Int
    public var wrist: Wrist
    public init(data: StopData, progress: Rules.Progress, calendar: Calendar = .current) {
        started = progress.started; startDay = data.settings.startDay
        lastComplaintDay = data.liveComplaints.last.map { Day.text($0.at, calendar: calendar) } ?? ""
        longest = progress.longest; wrist = progress.wrist
    }
    public init(started: Bool, startDay: String, lastComplaintDay: String, longest: Int, wrist: Wrist) {
        self.started = started; self.startDay = startDay; self.lastComplaintDay = lastComplaintDay; self.longest = longest; self.wrist = wrist
    }

    /// The count on a given moment: the free days since the later of the start day and the day after the last
    /// complaint, up to yesterday. A complaint today = 0. Same answer as `Rules.progress` (tested).
    public func count(at now: Date, calendar: Calendar = .current) -> Int {
        guard started, let start = Day.date(startDay, calendar: calendar) else { return 0 }
        let today = calendar.startOfDay(for: now)
        var from = start
        if let last = Day.date(lastComplaintDay, calendar: calendar) {
            if last >= today { return 0 }
            if let after = calendar.date(byAdding: .day, value: 1, to: last), after > from { from = after }
        }
        return max(0, calendar.dateComponents([.day], from: from, to: today).day ?? 0)
    }
    public func longest(at now: Date, calendar: Calendar = .current) -> Int { max(longest, count(at: now, calendar: calendar)) }
}
