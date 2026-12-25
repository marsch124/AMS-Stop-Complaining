import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part).
// The screens only draw it. The truth is the code: a line describes only what is on a screen in this version.

public enum Guide {
    public static let appVersion = "0.3.1"

    /// A numbered circle on a picture, given as fractions (0…1) of the picture's width and height.
    public struct Circle: Sendable, Equatable {
        public let number: Int
        public let x: Double
        public let y: Double
        public init(_ number: Int, x: Double, y: Double) { self.number = number; self.x = x; self.y = y }
    }

    /// One line: one short sentence. A number 1…9 matches a numbered circle on the picture.
    public struct Line: Sendable, Equatable {
        public let number: Int?
        public let text: String
        public init(_ text: String, number: Int? = nil) { self.number = number; self.text = text }
    }

    /// One mark or colour with its meaning in a few plain words.
    public struct Sign: Sendable, Equatable, Identifiable {
        public let id: String
        public let symbol: String
        public let hex: String
        public let name: String
        public let meaning: String
        public init(id: String, symbol: String, hex: String, name: String, meaning: String) {
            self.id = id; self.symbol = symbol; self.hex = hex; self.name = name; self.meaning = meaning
        }
    }

    public struct Part: Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
        /// An SF Symbol.
        public let symbol: String
        public let hex: String
        /// Asset name without the `-day` / `-night` ending; nil = no picture.
        public let picture: String?
        public let lines: [Line]
        public let circles: [Circle]
        public let signs: [Sign]
    }

    private static func part(_ id: String, _ title: String, _ symbol: String, _ hex: String, picture: String? = nil,
                             circles: [Circle] = [], signs: [Sign] = [], _ lines: [Line]) -> Part {
        Part(id: id, title: title, symbol: symbol, hex: hex, picture: picture, lines: lines, circles: circles, signs: signs)
    }

    public static let signs: [Sign] = [
        Sign(id: "band", symbol: "hand.raised.fingers.spread.fill", hex: "E3AE8A", name: "Two hands, one skin-coloured", meaning: "Your two hands as you see them. The skin-coloured hand is the wrist your band is on now; the grey one is the other wrist."),
        Sign(id: "blue", symbol: "circle.circle.fill", hex: "2563EB", name: "Blue", meaning: "Your band, and the I complained button."),
        Sign(id: "switch", symbol: "exclamationmark.bubble.fill", hex: "2563EB", name: "Blue speech bubble with !", meaning: "A complaint you said out loud."),
        Sign(id: "caught", symbol: "hand.raised.fill", hex: "C2377A", name: "Berry hand", meaning: "Caught it in time. Never resets."),
        Sign(id: "week1", symbol: "circle.fill", hex: "2563EB", name: "Blue dot or filled day", meaning: "A free day in week 1 (days 1 to 7)."),
        Sign(id: "week2", symbol: "circle.fill", hex: "2E9E5B", name: "Green dot or filled day", meaning: "A free day in week 2 (days 8 to 14)."),
        Sign(id: "week3", symbol: "circle.fill", hex: "E5A800", name: "Gold dot or filled day", meaning: "A free day in week 3 (days 15 to 21)."),
        Sign(id: "ahead", symbol: "circle.fill", hex: "C9D3E6", name: "Pale dot", meaning: "Today's ring: a day still to come."),
        Sign(id: "today", symbol: "circle.fill", hex: "D9821F", name: "Orange dot or filled day", meaning: "The day that runs now. It ends at 7 pm."),
        Sign(id: "restart", symbol: "circle", hex: "2563EB", name: "Blue ring around a day", meaning: "History: started again that day."),
        Sign(id: "dot", symbol: "circle.fill", hex: "C2377A", name: "Berry dot under a day", meaning: "History: you caught one that day."),
        Sign(id: "counts", symbol: "quote.bubble.fill", hex: "A2845E", name: "Brown speech bubble", meaning: "What counts as a complaint."),
        Sign(id: "nocount", symbol: "equal", hex: "8E8E93", name: "Grey, \"Doesn't count\"", meaning: "Doesn't count: not a complaint, the band stays."),
        Sign(id: "evening", symbol: "moon.stars.fill", hex: "5856D6", name: "Moon with stars, indigo", meaning: "The evening check."),
        Sign(id: "evdone", symbol: "checkmark.circle.fill", hex: "5856D6", name: "Indigo tick", meaning: "Today's evening check is filled in."),
        Sign(id: "photo", symbol: "photo.fill", hex: "007AFF", name: "Blue photo", meaning: "Photos: added, chosen or taken."),
        Sign(id: "cloud", symbol: "icloud.and.arrow.down", hex: "007AFF", name: "Cloud with arrow", meaning: "A photo still coming from iCloud."),
        Sign(id: "amber", symbol: "calendar", hex: "D9821F", name: "Orange words and numbers", meaning: "The History tab and the Free days figure."),
        Sign(id: "kind", symbol: "hand.point.right", hex: "A2845E", name: "Brown", meaning: "What counts, and what you say most often."),
        Sign(id: "alarm", symbol: "exclamationmark.triangle.fill", hex: "FF3B30", name: "Red triangle", meaning: "Something was not saved or did not open."),
    ]

    public static let parts: [Part] = [
        part("today", "Today", "sun.max.fill", "2563EB", picture: "guide-today",
             circles: [Circle(1, x: 0.86, y: 0.25), Circle(2, x: 0.82, y: 0.464), Circle(3, x: 0.965, y: 0.54), Circle(4, x: 0.9, y: 0.617), Circle(5, x: 0.9, y: 0.703)], [
            Line("The ring has a dot for each of the 21 days, in three weeks. The big number is the day you are on.", number: 1),
            Line("The two hands show which wrist your band is on now: the skin-coloured hand.", number: 2),
            Line("Longest run, all free days, and how often you caught it today.", number: 3),
            Line("\"I complained\" switches the band and starts again at day 0.", number: 4),
            Line("\"Caught it in time\" counts a stopped one; the count stays.", number: 5),
        ]),
        part("turn", "Turn it around", "exclamationmark.bubble.fill", "2563EB", picture: "guide-turn",
             circles: [Circle(1, x: 0.92, y: 0.267), Circle(2, x: 0.92, y: 0.462), Circle(3, x: 0.92, y: 0.689)], [
            Line("Right after \"I complained\": pick what it was.", number: 1),
            Line("Say it again, better: \"I get to …\" or a request.", number: 2),
            Line("Add a photo of what set it off, if you like.", number: 3),
            Line("Cancel means a mis-tap: the band goes back."),
        ]),
        part("counts", "What counts?", "quote.bubble.fill", "A2845E", picture: "guide-counts",
             circles: [Circle(1, x: 0.92, y: 0.21), Circle(2, x: 0.92, y: 0.73), Circle(3, x: 0.92, y: 0.89)], [
            Line("A complaint: out loud, about what is wrong, no request. Gossip, criticism and sarcasm count.", number: 1),
            Line("Not sure? Answer three questions and get a clear yes or no.", number: 2),
            Line("Add your own rules: what counts for you, and what doesn't.", number: 3),
            Line("It has its own tab. It also opens from Turn it around."),
        ]),
        part("evening", "Evening check", "moon.stars.fill", "5856D6", picture: "guide-evening",
             circles: [Circle(1, x: 0.92, y: 0.27), Circle(2, x: 0.92, y: 0.417), Circle(3, x: 0.62, y: 0.547)], [
            Line("Write what went well today.", number: 1),
            Line("Add up to four photos of the day.", number: 2),
            Line("Switch on PARAGON and the line lands in today's daily note.", number: 3),
            Line("A reminder comes at the time set in Settings."),
        ]),
        part("history", "History", "calendar", "D9821F", picture: "guide-history",
             circles: [Circle(1, x: 0.93, y: 0.56), Circle(2, x: 0.55, y: 0.668), Circle(3, x: 0.55, y: 0.819)], [
            Line("Each day of the month; tap one to see everything of it.", number: 1),
            Line("What you said most often, catches, and days started again.", number: 2),
            Line("Your stage from the book: unaware, aware, trying, done.", number: 3),
            Line("Year shows every month in one line each."),
        ]),
        part("photos", "Photos", "photo.on.rectangle", "007AFF", picture: "guide-photos", circles: [Circle(1, x: 0.32, y: 0.37)], [
            Line("Every photo by day, newest first; tap one to see it big.", number: 1),
            Line("A blue speech bubble means the photo belongs to a complaint."),
            Line("Photos travel through iCloud with everything else."),
        ]),
        part("quick", "Without opening the app", "lock.iphone", "2563EB", picture: nil, [
            Line("Put \"I complained\" on the Action Button: iPhone Settings › Action Button › Controls."),
            Line("Or on the Lock Screen and in Control Center, with \"Caught it in time\"."),
            Line("The Lock Screen widget shows your day and your wrist."),
            Line("Walk Through can open the evening check and show your day on its Board."),
        ]),
        part("settings", "Settings", "gearshape.fill", "2F6FB7", picture: "guide-settings", circles: [], [
            Line("Change the start day or wrist, or start over from today."),
            Line("Set the evening reminder and your other apps."),
            Line("Safety copies put everything back as it was on a day."),
        ]),
        part("signs", "Signs in this app", "info.circle.fill", "8E8E93", picture: nil, signs: signs, [
            Line("Every mark and colour, and what it means."),
        ]),
    ]
}
