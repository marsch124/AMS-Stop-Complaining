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
        ChangeEntry(version: "0.3.3", date: "26 Dec 2026", new: [], changed: [], fixed: [
            "The first evening reminder. Before: after you allowed notifications, it was only planned at the next start of the app. Now: it is planned at once.",
            "A tap on the reminder while a page is open. Before: only a short notice, often hidden behind that page. Now: the evening check opens by itself when you close the page.",
            "A reminder tapped after midnight. Before: it opened the check of the new date. Now: it opens the check of the evening it came on.",
        ]),
        ChangeEntry(version: "0.3.2", date: "26 Dec 2026", new: [], changed: [], fixed: [
            "The app no longer crashes when you tap the evening reminder. Before, a tap on it could close the app while it was opening. Now the tap opens the evening check, as it should.",
            "The app no longer stands still at the start while it plans the evening reminder. Before, the screen waited until iOS had answered; now this happens in the background.",
        ]),
        ChangeEntry(version: "0.3.1", date: "25 Dec 2026", new: [], changed: [
            "Today: the two hands under the ring look friendlier. The hand whose wrist has your band is now skin-coloured (it was nearly black), the other hand stays pale grey.",
            "Today: the blue bar under the hand is gone, and so is the small grey bar under the other hand. The colour of the hand alone says where your band is.",
            "How it works › Signs in this app: \"Two hands, one skin-coloured\" replaces \"Two hands, a blue bar under one\".",
        ], fixed: []),
        ChangeEntry(version: "0.3", date: "25 Dec 2026", new: [
            "Today: the ring is now 21 dots, one for each day, in three groups of seven — the three weeks. A finished free day is a full dot, the day that runs now is orange, days still to come are pale. A row under the ring says what the colours mean.",
            "A day now ends at 7 pm (19:00), no longer at midnight. At 7 pm a day without a complaint becomes a free day: its dot fills, Free days goes up by one and History shows it — so you see it at your evening check. Today then says \"Day 3 is done: a free day\" until midnight.",
            "From 7 pm on, the next day runs. A complaint after 7 pm counts for that next day; the day that just ended stays a free day.",
            "\"What counts\" is now a tab of its own at the bottom, between History and Settings.",
            "Each week has its own colour: week 1 blue, week 2 green, week 3 gold. The dots of the ring and the free days in History use them.",
        ], changed: [
            "Today: the big number is now the day you are on. On your third day it says \"Day 3\". Before, it said \"Day 2\" there, because it counted only the days that were over — while History already showed a third day.",
            "After a complaint, Today says \"Day 0\" and when day 1 begins (the next 7 pm).",
            "The lilac is gone; it is no longer the colour of the app. Your band and \"I complained\" are blue. \"Caught it in time\" is berry (it was green; green is week 2 now). Today stays orange. The app icon is blue.",
            "The two arrows are gone. \"I complained\", a complaint in a list and a complaint's photo now carry a speech bubble with an exclamation mark. In History, Year, the days that started again carry the same ring as in Month.",
            "Today: the words \"Band on left wrist\" are now a picture: your two hands as you see them in front of you, with the blue band under the wrist it is on. When you complain, the band slides to the other hand.",
            "Today: the line under \"I complained\" (\"Switches your band and starts again at day 0\") is gone.",
            "Today: the evening check card shows your first photo of the day as a small picture (with \"+2\" when there are more) and a large tick once it is filled in. Before, it showed a small photo sign with a number and a small tick.",
            "Today: \"What counts as a complaint?\" under the buttons is gone, and so is its row in Settings — it has its tab now.",
            "The Lock Screen and Home Screen widget shows the day you are on, like Today, and moves on at 7 pm.",
            "The evening check and the line sent to PARAGON name the day the check is about: after 7 pm that is the day that just ended.",
            "The evening check itself stays with the date: until midnight it is the check of that date.",
            "Nothing in the past moved: days before 25 Dec 2026 keep their end at midnight.",
            "For Walk Through's Board and Tracking the figure stays the finished free days (\"2 of 21\"), and counts a day that ended at 7 pm only from midnight on, so Tracking never ticks a wrong day. The Board's second line now says which day runs.",
        ], fixed: []),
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
