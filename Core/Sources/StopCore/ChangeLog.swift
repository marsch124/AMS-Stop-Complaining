import Foundation

// "What's new": every version, newest first. All words are plain English.

public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String
    public let date: String
    public let new: [String]
    public let changed: [String]
    public let fixed: [String]
    public var id: String { version }
}

public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.1", date: "16 Dec 2026", new: [
            "The first version, after the book A Complaint Free World by Will Bowen: 21 days in a row without complaining out loud.",
            "First start: pick the wrist your band starts on, then \"Start today\".",
            "Today: a purple ring counts your complaint-free days in a row, up to 21 (\"Day 7 of 21\"). A chip says which wrist your band is on now.",
            "Three figures under the ring: your longest run, all your free days, and how often you caught it today.",
            "\"I complained\" (purple): switches your band to the other wrist and starts again at day 0. The line under the button says so.",
            "\"Caught it in time\" (green): counts a complaint you stopped before saying it. Your count and your band stay.",
            "Turn it around: right after \"I complained\", pick what it was (complaint, gossip, criticism, sarcasm), say it again better (\"I get to …\" or \"Could we …\"), and add a photo of what set it off. All optional. Cancel means a mis-tap: the band goes back.",
            "Today's complaints are listed on Today; tap one to change it or remove it.",
            "What counts as a complaint?: the book's meaning in plain words — out loud, about what is wrong, without a request; gossip, criticism and sarcasm count; facts, requests and thoughts don't. Opens from Today, from Turn it around and from Settings.",
            "Does it count?: three yes-or-no questions give a clear answer. From Today it offers \"I complained\"; from Turn it around it offers \"Take it back\" when it did not count.",
            "My own rules: add what counts for you (\"Moaning about the weather counts\") or what doesn't. Change or remove them any time; they sync through iCloud.",
            "Evening check: \"What went well today?\" with up to four photos of the day, chosen from your library or taken with the camera.",
            "A daily evening reminder at the time you pick (21:00 at first). A tap on it opens the evening check.",
            "PARAGON: switch on \"Also write it in PARAGON\" and, on Save, your evening line goes into today's daily note.",
            "History, Month: every day of the month — filled purple = free day, purple ring = started again, green dot = caught one, today with an extra ring. Tap a day to see its complaints, catches, evening and photos.",
            "History also shows what you say most often that month, how often you caught it, how many days started again, and your stage from the book (unaware, aware, trying, done).",
            "History, Year: one line per month with its free days, restarts and catches. Tap a month to open it.",
            "History, Photos: every photo by day, newest first. Tap one to see it big. A purple mark means it belongs to a complaint.",
            "Action Button, Lock Screen and Control Center: \"I complained\" and \"Caught it in time\" as buttons. One press opens the app and does it.",
            "Lock Screen and Home Screen widget \"Day of 21\": your count and your band's wrist. It moves on by itself at midnight.",
            "Siri and Shortcuts: \"I complained in Stop Complaining\", \"Caught it in Stop Complaining\", \"Evening check in Stop Complaining\".",
            "Walk Through: it can open amsstop://evening, amsstop://complained or amsstop://today, and this app hands its Board the figure \"7 of 21\" (once Walk Through has the tile).",
            "Settings: change the start day or wrist, start over from today (nothing is removed), the evening reminder, your other apps, iCloud, safety copies, How it works, What's new and the version.",
            "Everything is saved in iCloud Drive, photos too, and kept on this iPhone as well. A safety copy is made every day; 60 are kept.",
        ], changed: [], fixed: []),
    ]
}
