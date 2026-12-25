import Foundation

// The rules of the book, as plain functions of the data and the moment — tested in Core/Tests.
//
// A DAY of the count ends at 7 pm (`DayClock`; at midnight for everything before 25 Dec 2026). "Today" below is
// always the day of the count that runs now — after 7 pm that is already the next date.
// A FREE DAY is a whole day of the count, from the first day on and before today, with no complaint said.
// The COUNT is how many free days in a row lie right before today; a complaint today makes it 0.
// The DAY ("Day 3 of 21", since 0.3) is the day you are on: the count + 1, or 0 after a complaint today
// (0.1–0.2.1 wrote the count as "Day 2" while the calendar showed a third day — his report, 25 Dec 2026).
// Today never counts until it is over. A caught complaint never changes the count.
// The band starts on the wrist picked at the start and changes wrist with every complaint.

public enum Rules {
    public static let goal = 21

    /// How a day looks in History.
    public enum DayState: Equatable { case beforeStart, free, restarted, today, todayRestarted, future }

    /// Everything the screens show, worked out once per change.
    public struct Progress: Equatable {
        public var count: Int
        public var longest: Int
        public var freeDays: Int
        public var wrist: Wrist
        public var caughtToday: Int
        public var complainedToday: Int
        public var stage: Stage
        public var started: Bool
        /// The day you are on: count + 1; 0 after a complaint today, before the start day, or when not started.
        public var day: Int
        /// Between 7 pm and midnight, with the day that just ended a free day and nothing said since:
        /// the screen may say "Day N is done". (The evening check is about that day.)
        public var doneTonight: Bool
        /// For the other apps (Walk Through's Board, Tracking), which think in calendar dates: the free days in a
        /// row before today's DATE, and 0 when that date had a complaint. The same as `count` until 7 pm; after
        /// 7 pm it leaves the day that just ended out until midnight, so Tracking never ticks a wrong day.
        public var countByDate: Int
        /// The number of the day the evening check is about — the day of today's DATE: until 7 pm the day you are
        /// on; after 7 pm the day that just ended (also when something was said since). 0 when that date had a complaint.
        public var eveningDay: Int
        public init(count: Int, longest: Int, freeDays: Int, wrist: Wrist, caughtToday: Int, complainedToday: Int, stage: Stage, started: Bool,
                    day: Int? = nil, doneTonight: Bool = false, countByDate: Int? = nil, eveningDay: Int? = nil) {
            self.countByDate = countByDate ?? count
            let d = day ?? (started && complainedToday == 0 ? count + 1 : 0)
            self.eveningDay = eveningDay ?? d
            self.count = count; self.longest = longest; self.freeDays = freeDays; self.wrist = wrist; self.caughtToday = caughtToday
            self.complainedToday = complainedToday; self.stage = stage; self.started = started
            self.day = d; self.doneTonight = doneTonight
        }

        /// The goal is reached (or was, in an earlier run).
        public var everDone: Bool { longest >= Rules.goal }
        /// 0…1 for the ring; full once 21 is reached.
        public var ring: Double { min(1, Double(count) / Double(Rules.goal)) }
    }

    public static func progress(_ data: StopData, now: Date = Date(), calendar: Calendar = .current) -> Progress {
        let today = DayClock.day(of: now, calendar: calendar)
        let complaintDays = Set(data.liveComplaints.map { DayClock.day(of: $0.at, calendar: calendar) })
        let caughtToday = data.liveCatches.filter { DayClock.day(of: $0.at, calendar: calendar) == today }.count
        let complainedToday = data.liveComplaints.filter { DayClock.day(of: $0.at, calendar: calendar) == today }.count
        // The band switches once per complaint said since the start day (earlier ones were before this start).
        let since = data.settings.started ? data.liveComplaints.filter { DayClock.day(of: $0.at, calendar: calendar) >= data.settings.startDay }.count
                                          : data.liveComplaints.count
        let wrist = since % 2 == 0 ? data.settings.startWrist : data.settings.startWrist.other
        guard data.settings.started, let start = Day.date(data.settings.startDay, calendar: calendar),
              let todayDate = Day.date(today, calendar: calendar) else {
            return Progress(count: 0, longest: 0, freeDays: 0, wrist: wrist, caughtToday: caughtToday, complainedToday: complainedToday,
                            stage: .unaware, started: false, day: 0)
        }
        // Walk the days from the start to yesterday once.
        var run = 0, longest = 0, free = 0
        var d = start
        let date = Day.text(now, calendar: calendar)
        var runBeforeDate = 0
        while d < todayDate {
            let key = Day.text(d, calendar: calendar)
            if key == date { runBeforeDate = run }
            if complaintDays.contains(key) { run = 0 } else { run += 1; free += 1; longest = max(longest, run) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        let count = complaintDays.contains(today) ? 0 : run
        // A start day still ahead: no day runs yet.
        let day = todayDate < start || complaintDays.contains(today) ? 0 : count + 1
        // After 7 pm the calendar still shows the date that just ended: was that a free day?
        let doneTonight = date < today && count > 0 && complainedToday == 0
        let countByDate = date == today ? count : (complaintDays.contains(date) ? 0 : runBeforeDate)
        // The date's own day number (after 7 pm the date is the day that just ended); 0 = a complaint on that date,
        // -1 = that date lies before the start day (a start this evening at 19:00).
        let eveningDay = date == today ? day : (date < data.settings.startDay ? -1 : complaintDays.contains(date) ? 0 : runBeforeDate + 1)
        return Progress(count: count, longest: longest, freeDays: free, wrist: wrist, caughtToday: caughtToday,
                        complainedToday: complainedToday, stage: Stage.of(longest: longest), started: true,
                        day: day, doneTonight: doneTonight, countByDate: countByDate, eveningDay: eveningDay)
    }

    // MARK: The ring — one dot per day, three weeks of seven

    /// One of the 21 dots: a finished free day of this run, the day that runs now, or a day still to come.
    public enum Dot: Equatable { case done, today, ahead }
    /// The 21 dots of the ring, day 1 first. After a complaint today (day 0) no dot is today's.
    public static func dots(_ p: Progress) -> [Dot] {
        let done = min(max(p.count, 0), goal)
        return (0..<goal).map { i in i < done ? .done : (i == done && p.day > 0 ? .today : .ahead) }
    }
    /// "Day 3 of 21" for the widget, the evening check and the lines handed to other apps; from day 22 on
    /// (21 free days are done) "21 days done" — never "Day 22 of 21".
    /// A negative day = before the start day: "Before day 1" (never "Day 0", which means a complaint).
    public static func dayLine(_ day: Int) -> String { day > goal ? "\(goal) days done" : day < 0 ? "Before day 1" : "Day \(day) of \(goal)" }
    /// The week (1, 2, 3) a day of a run lies in; from day 22 on it stays week 3.
    public static func week(ofRunDay n: Int) -> Int { min(3, max(1, (n - 1) / 7 + 1)) }

    /// The state of one day ("2026-12-16") for the month view.
    public static func state(of day: String, _ data: StopData, now: Date = Date(), calendar: Calendar = .current) -> DayState {
        state(of: day, in: DayIndex(data, now: now, calendar: calendar), now: now, calendar: calendar)
    }

    /// Which days had a complaint, worked out once — History asks for hundreds of days per look.
    public struct DayIndex {
        public let complaintDays: Set<String>
        public let catchDays: [String: Int]
        public let startDay: String
        public let started: Bool
        /// For every finished free day: which day of its run it was (1, 2, 3 …) — History colours it by its week.
        public let runDay: [String: Int]
        public init(_ data: StopData, now: Date = Date(), calendar: Calendar = .current) {
            complaintDays = Set(data.liveComplaints.map { DayClock.day(of: $0.at, calendar: calendar) })
            var c: [String: Int] = [:]
            for k in data.liveCatches { c[DayClock.day(of: k.at, calendar: calendar), default: 0] += 1 }
            catchDays = c
            startDay = data.settings.startDay
            started = data.settings.started
            var places: [String: Int] = [:]
            if started, var d = Day.date(startDay, calendar: calendar), let end = Day.date(DayClock.day(of: now, calendar: calendar), calendar: calendar) {
                var run = 0
                while d < end {
                    let key = Day.text(d, calendar: calendar)
                    if complaintDays.contains(key) { run = 0 } else { run += 1; places[key] = run }
                    guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
                    d = next
                }
            }
            runDay = places
        }
    }
    public static func state(of day: String, in index: DayIndex, now: Date = Date(), calendar: Calendar = .current) -> DayState {
        let today = DayClock.day(of: now, calendar: calendar)
        if day > today { return .future }
        // Days before the start are never "started again" — that run had not begun.
        guard index.started, day >= index.startDay else { return day == today ? .today : .beforeStart }
        let complained = index.complaintDays.contains(day)
        if day == today { return complained ? .todayRestarted : .today }
        return complained ? .restarted : .free
    }

    /// How a day is drawn in History. One mark, one meaning: a disc in its week's colour is ONLY a finished free day, a purple
    /// ring is ONLY a day that started again, and today has a disc of its own (today is not over, so it is never
    /// drawn as a free day).
    public struct DayMark: Equatable {
        public enum Disc: Equatable { case none, free, today }
        public var disc: Disc
        public var ring: Bool
    }
    public static func mark(_ state: DayState) -> DayMark {
        switch state {
        case .free: DayMark(disc: .free, ring: false)
        case .restarted: DayMark(disc: .none, ring: true)
        case .today: DayMark(disc: .today, ring: false)
        case .todayRestarted: DayMark(disc: .today, ring: true)
        case .future, .beforeStart: DayMark(disc: .none, ring: false)
        }
    }

    public static func complaints(on day: String, _ data: StopData, calendar: Calendar = .current) -> [Complaint] {
        data.liveComplaints.filter { DayClock.day(of: $0.at, calendar: calendar) == day }
    }
    public static func catches(on day: String, _ data: StopData, calendar: Calendar = .current) -> [Catch] {
        data.liveCatches.filter { DayClock.day(of: $0.at, calendar: calendar) == day }
    }

    /// The kind said most often in a month ("2026-12"), with how often; nil when no complaint had a kind.
    /// Two kinds equally often: the one first in the book's order.
    public static func mostOften(month: String, _ data: StopData, calendar: Calendar = .current) -> (kind: Kind, times: Int)? {
        var n: [Kind: Int] = [:]
        for c in data.liveComplaints where DayClock.day(of: c.at, calendar: calendar).hasPrefix(month) { if let k = c.knownKind { n[k, default: 0] += 1 } }
        let best = Kind.allCases.compactMap { k in n[k].map { (k, $0) } }.max { a, b in a.1 < b.1 || (a.1 == b.1 && Kind.allCases.firstIndex(of: a.0)! > Kind.allCases.firstIndex(of: b.0)!) }
        return best.map { (kind: $0.0, times: $0.1) }
    }

    /// Every photo, newest first, with the day it belongs to and where it came from.
    public struct PhotoItem: Equatable, Identifiable {
        public var id: String { file }
        public var file: String
        public var day: String
        public var fromComplaint: Bool
        public var caption: String
        public init(file: String, day: String, fromComplaint: Bool, caption: String) {
            self.file = file; self.day = day; self.fromComplaint = fromComplaint; self.caption = caption
        }
    }
    public static func photos(_ data: StopData, calendar: Calendar = .current) -> [PhotoItem] {
        var out: [PhotoItem] = []
        for c in data.liveComplaints where !c.photo.isEmpty {
            out.append(PhotoItem(file: c.photo, day: DayClock.day(of: c.at, calendar: calendar), fromComplaint: true,
                                 caption: c.better.isEmpty ? (c.knownKind?.title ?? "Complaint") : c.better))
        }
        for e in data.liveEvenings { for p in e.photos { out.append(PhotoItem(file: p, day: e.day, fromComplaint: false, caption: e.wentWell)) } }
        return out.sorted { $0.day > $1.day }
    }

    /// Photo files no live record points at any more — safe to remove from the Photos folder.
    /// Tombstoned records keep no claim: a removal is final. Unreadable records are searched as text so a
    /// photo a NEWER version still uses is never removed.
    public static func unusedPhotos(files: [String], _ data: StopData) -> [String] {
        var used = Set(data.liveComplaints.map(\.photo)).union(data.evenings.filter { !$0.isRemoved }.flatMap(\.photos))
        let raw = (data.unreadableComplaints + data.unreadableEvenings).compactMap { try? JSONEncoder.line.encode($0) }
            .compactMap { String(data: $0, encoding: .utf8) }.joined()
        for f in files where raw.contains(f) { used.insert(f) }
        return files.filter { !used.contains($0) }
    }
}

/// The four stages from the book, read off the longest run so far.
public enum Stage: Int, CaseIterable, Sendable {
    case unaware = 1, aware, trying, done
    public var title: String {
        switch self {
        case .unaware: "Unaware"
        case .aware: "Aware"
        case .trying: "Trying"
        case .done: "Done"
        }
    }
    /// One plain line for the guide and the History card.
    public var meaning: String {
        switch self {
        case .unaware: "You don't yet notice how often you complain."
        case .aware: "You notice it — the band switches a lot."
        case .trying: "You catch most of them; runs get longer."
        case .done: "21 days in a row: complaining is no longer a habit."
        }
    }
    /// Longest run 0–2 days: unaware; 3–9: aware; 10–20: trying; 21 or more: done.
    public static func of(longest: Int) -> Stage {
        switch longest {
        case ..<3: .unaware
        case ..<10: .aware
        case ..<21: .trying
        default: .done
        }
    }
}

/// What counts as a complaint — the book's idea in plain words, and the three-question check.
public enum WhatCounts {
    public static let meaning = "A complaint is talking out loud about what is wrong, without asking for a change."
    public static let lines: [(symbol: String, text: String, counts: Bool)] = [
        ("exclamationmark.bubble.fill", "Grumbling about a person, a thing or a situation — counts.", true),
        ("person.2.fill", "Gossip: talking about someone who is not there — counts.", true),
        ("hand.thumbsdown.fill", "Criticism and sarcasm — count.", true),
        ("checkmark.bubble.fill", "A plain fact (\"the train is late\") — does not count.", false),
        ("questionmark.bubble.fill", "A request to someone who can change it — does not count.", false),
        ("brain.head.profile", "A thought you keep to yourself — does not count.", false),
    ]
    /// The check, in order. A "no" at any step means: it does not count.
    public static let questions = [
        "Did you say it out loud (or write it to someone)?",
        "Was it about what is wrong — not a plain fact?",
        "Was there no request to someone who can change it?",
    ]
    /// The verdict after the answers so far: nil while still asking.
    public static func verdict(_ answers: [Bool]) -> Bool? {
        if answers.contains(false) { return false }
        return answers.count >= questions.count ? true : nil
    }
}
