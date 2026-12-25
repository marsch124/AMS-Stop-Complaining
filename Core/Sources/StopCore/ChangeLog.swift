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
        ChangeEntry(version: "0.2.1", date: "25 Dec 2026", new: [], changed: [
            "History, Month: today's disc is now orange, the colour of the History tab, with a white number. In 0.2 it was black by day and white at night.",
            "The \"Today\" sign in the row under the days is orange too.",
        ], fixed: []),
        ChangeEntry(version: "0.2", date: "25 Dec 2026", new: [
            "History, Month: the row of signs under the days now also shows \"Today\".",
        ], changed: [
            "History, Month: today is now a disc of its own — black by day, white at night — with the day's number inside. Before, today was a pale purple disc with an extra purple ring, which looked like a free day and a started-again day at once.",
            "A purple disc now only ever means a finished free day, and a purple ring only ever means a day that started again. When you complained today, the purple ring sits around today's disc.",
            "The app opens from the copy it keeps on this iPhone, at once. iCloud is read and written in the background from then on; another device's changes appear a moment later by themselves.",
            "The app listens for changes from iCloud only while it is on screen, as Apple asks.",
            "The file in iCloud is now stored the way iCloud expects, so iCloud can send and replace it while the iPhone is locked. The copy on this iPhone keeps the stricter lock.",
        ], fixed: [
            "The app could freeze when you opened it. At every start it asked iCloud for its folder, read your file four times and wrote it once — all before the screen could move. When iCloud was slow to answer, the app stood still. None of this holds up the screen any more.",
            "iCloud reports one change in several steps; each step made the app read the file twice. Now they become one read.",
            "A wait for iCloud now gives up after 20 seconds (reading) or 30 seconds (writing) and is tried again later, instead of waiting without end.",
            "The Lock Screen button and the Action Button are saved at once, also while iCloud has not answered yet. Before, the press waited for iCloud.",
            "The file in iCloud is no longer written again at every start when nothing changed.",
            "Adding a photo no longer waits for iCloud. On the Safety copies page, what each copy holds is read in the background.",
            "\"Sync now\" says \"Syncing…\" until the file is really written.",
            "If iCloud does not answer, Today says so after 3 seconds: your changes are saved on this iPhone and sent on later.",
            "If a start is ever slow again, the app writes down what it waited for (times only, nothing of your days) so the cause can be found.",
        ]),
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
