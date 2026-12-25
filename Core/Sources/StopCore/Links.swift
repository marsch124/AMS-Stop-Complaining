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
        let head = "Stop Complaining — " + (progress.eveningDay > Rules.goal ? "\(Rules.goal) days done" : progress.eveningDay < 0 ? "before day 1" : "day \(progress.eveningDay) of \(Rules.goal)")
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
/// container. Same contract as Walk Through's `GlanceFile` (tile, figure, line, bar, doneToday, updated, day).
/// Tracking reads the same file: it ticks the N days before `day`, N = the number the figure starts with. So the
/// figure stays "N of 21" with N = finished free days in a row before today's DATE (`countByDate`) — never the
/// day you are on, and after 7 pm not yet the day that just ended (Tracking would tick one day too far back);
/// 0 when today's date had a complaint.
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
    /// The calendar date the figures are for ("2026-12-25"). Walk Through 0.6 and Tracking 2.7.1 read it.
    public var day: String

    // Figure, bar and line all go by the calendar date in `day` (after 19:00 that is the day that just ended),
    // so the tile never says "20 of 21" beside "21 days done".
    public init(progress: Rules.Progress, eveningDone: Bool, now: Date = .stamp, calendar: Calendar = .current) {
        tile = WalkGlance.tile
        figure = progress.started ? "\(progress.countByDate) of \(Rules.goal)" : "Not started"
        let longest = "longest run \(progress.longest) " + (progress.longest == 1 ? "day" : "days")
        line = !progress.started ? "Open to start" : progress.eveningDay > Rules.goal ? "\(Rules.goal) days done · \(longest)" : progress.eveningDay > 0 ? "Day \(progress.eveningDay) · \(longest)" : progress.eveningDay < 0 ? "Day 1 begins at 19:00 · \(longest)" : "Started again · \(longest)"
        bar = min(1, Double(progress.countByDate) / Double(Rules.goal))
        doneToday = eveningDone
        updated = now
        day = Day.text(now, calendar: calendar)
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
        lastComplaintDay = data.liveComplaints.last.map { DayClock.day(of: $0.at, calendar: calendar) } ?? ""
        longest = progress.longest; wrist = progress.wrist
    }
    public init(started: Bool, startDay: String, lastComplaintDay: String, longest: Int, wrist: Wrist) {
        self.started = started; self.startDay = startDay; self.lastComplaintDay = lastComplaintDay; self.longest = longest; self.wrist = wrist
    }

    /// The count on a given moment: the free days since the later of the start day and the day after the last
    /// complaint, up to yesterday. A complaint today = 0. Same answer as `Rules.progress` (tested).
    /// "Today" is the day of the count (`DayClock`: it ends at 7 pm), as everywhere.
    public func count(at now: Date, calendar: Calendar = .current) -> Int {
        guard started, let start = Day.date(startDay, calendar: calendar),
              let today = Day.date(DayClock.day(of: now, calendar: calendar), calendar: calendar) else { return 0 }
        var from = start
        if let last = Day.date(lastComplaintDay, calendar: calendar) {
            if last >= today { return 0 }
            if let after = calendar.date(byAdding: .day, value: 1, to: last), after > from { from = after }
        }
        return max(0, calendar.dateComponents([.day], from: from, to: today).day ?? 0)
    }
    public func longest(at now: Date, calendar: Calendar = .current) -> Int { max(longest, count(at: now, calendar: calendar)) }
    /// The day you are on ("Day 3"): the count + 1; 0 after a complaint today or before the start day.
    /// Same answer as `Rules.progress(...).day` (tested).
    public func day(at now: Date, calendar: Calendar = .current) -> Int {
        guard started, let start = Day.date(startDay, calendar: calendar),
              let today = Day.date(DayClock.day(of: now, calendar: calendar), calendar: calendar), today >= start else { return 0 }
        if let last = Day.date(lastComplaintDay, calendar: calendar), last >= today { return 0 }
        return count(at: now, calendar: calendar) + 1
    }
}
