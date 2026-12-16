import Foundation

// Everything AMS Stop Complaining stores. One file in iCloud (`stop.json`), merged record by record.
// 🚨 A new stored field anywhere in here: raise `StopData.currentFormat` by one in the same version.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented values.

/// What every record carries.
public struct Meta: Codable, Equatable {
    public var createdAt: Date
    public var modifiedAt: Date
    /// Removed records stay as a tombstone so the removal reaches the other devices.
    public var deletedAt: Date?
    public init(now: Date = .stamp) { createdAt = now; modifiedAt = now; deletedAt = nil }
    enum CodingKeys: String, CodingKey { case createdAt, modifiedAt, deletedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        createdAt = try c.get(.createdAt, Date(timeIntervalSince1970: 0))
        modifiedAt = try c.get(.modifiedAt, createdAt)
        deletedAt = try c.opt(.deletedAt)
    }
    public mutating func touch(_ now: Date = .stamp) { modifiedAt = now }
}

// MARK: - What it was

/// The four kinds of complaint the book names. Kept as text in the file, so a kind a newer version adds is never lost.
public enum Kind: String, CaseIterable, Identifiable, Sendable {
    case complaint, gossip, criticism, sarcasm
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .complaint: "Complaint"
        case .gossip: "Gossip"
        case .criticism: "Criticism"
        case .sarcasm: "Sarcasm"
        }
    }
    /// SF Symbol.
    public var symbol: String {
        switch self {
        case .complaint: "bubble.left"
        case .gossip: "person.2"
        case .criticism: "hand.point.right"
        case .sarcasm: "face.smiling.inverse"
        }
    }
    /// One plain line: what counts as this kind.
    public var meaning: String {
        switch self {
        case .complaint: "Saying out loud what is wrong, without a request."
        case .gossip: "Talking about someone who is not there, in a bad light."
        case .criticism: "Saying what someone else does wrong."
        case .sarcasm: "A dig dressed up as a joke."
        }
    }
}

// MARK: - The records

/// One complaint said out loud: the band switched wrists and the count started again.
public struct Complaint: Record {
    public static let kindName = "Complaint"
    public var id: String
    public var meta: Meta
    public var at: Date
    /// A `Kind` raw value; empty = not picked.
    public var kind: String
    /// "Say it again, better": the "I get to…" line or a request.
    public var better: String
    /// A photo of what set it off (file name in the Photos folder); empty = none.
    public var photo: String

    public init(id: String = newID("c"), at: Date = .stamp, kind: String = "", better: String = "", photo: String = "", now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.at = at; self.kind = kind; self.better = better; self.photo = photo
    }
    enum CodingKeys: String, CodingKey { case id, meta, at, kind, better, photo }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        at = try c.decode(Date.self, forKey: .at)
        kind = try c.get(.kind, ""); better = try c.get(.better, ""); photo = try c.get(.photo, "")
    }
    public var knownKind: Kind? { Kind(rawValue: kind) }
}

/// A complaint caught before it was said. It never switches the band.
public struct Catch: Record {
    public static let kindName = "Caught it"
    public var id: String
    public var meta: Meta
    public var at: Date
    public init(id: String = newID("k"), at: Date = .stamp, now: Date = .stamp) { self.id = id; meta = Meta(now: now); self.at = at }
    enum CodingKeys: String, CodingKey { case id, meta, at }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        at = try c.decode(Date.self, forKey: .at)
    }
}

/// The evening check of one day: what went well, and up to four photos. Its id IS the day ("2026-12-16"),
/// so two devices writing the same evening become one record.
public struct Evening: Record {
    public static let kindName = "Evening"
    public static let maxPhotos = 4
    public var id: String
    public var meta: Meta
    public var wentWell: String
    public var photos: [String]
    public var day: String { id }
    public init(day: String, wentWell: String = "", photos: [String] = [], now: Date = .stamp) {
        id = day; meta = Meta(now: now); self.wentWell = wentWell; self.photos = photos
    }
    enum CodingKeys: String, CodingKey { case id, meta, wentWell, photos }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        wentWell = try c.get(.wentWell, ""); photos = try c.get(.photos, [])
    }
    public var isEmpty: Bool { wentWell.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photos.isEmpty }
}

/// One of his own additions to "what counts as a complaint" — e.g. "Moaning about the weather counts."
public struct OwnRule: Record {
    public static let kindName = "OwnRule"
    public var id: String
    public var meta: Meta
    public var text: String
    /// true: this counts as a complaint (switch the band). false: this does not count.
    public var counts: Bool
    public init(id: String = newID("r"), text: String = "", counts: Bool = true, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.text = text; self.counts = counts
    }
    enum CodingKeys: String, CodingKey { case id, meta, text, counts }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Date(timeIntervalSince1970: 0)))
        text = try c.get(.text, ""); counts = try c.get(.counts, true)
    }
}

public enum Wrist: String, Codable, Sendable {
    case left, right
    public var other: Wrist { self == .left ? .right : .left }
    public var title: String { self == .left ? "left wrist" : "right wrist" }
}

/// The settings that travel between devices, replaced whole (the newest wins).
public struct Settings: Codable, Equatable {
    /// The first day of the challenge ("2026-12-16"); empty = not started yet.
    public var startDay: String
    /// Where the band was put on that first day.
    public var startWrist: Wrist
    public var eveningOn: Bool
    public var eveningHour: Int
    public var eveningMinute: Int
    /// When the reminder part (eveningOn, hour, minute) last changed.
    public var modifiedAt: Date
    /// When the start (day + wrist) was set, and whether it was CHOSEN (Change start / Start over / a restore)
    /// or only the first-start screen. Two first starts: the EARLIEST is the real one (a new phone comes later).
    /// A chosen start beats a first start; two chosen ones: the newest wins.
    public var startAt: Date
    public var startChosen: Bool
    public init(startDay: String = "", startWrist: Wrist = .left, eveningOn: Bool = true, eveningHour: Int = 21, eveningMinute: Int = 0,
                modifiedAt: Date = Date(timeIntervalSince1970: 0), startAt: Date = Date(timeIntervalSince1970: 0), startChosen: Bool = false) {
        self.startDay = startDay; self.startWrist = startWrist; self.eveningOn = eveningOn
        self.eveningHour = eveningHour; self.eveningMinute = eveningMinute; self.modifiedAt = modifiedAt
        self.startAt = startAt; self.startChosen = startChosen
    }
    enum CodingKeys: String, CodingKey { case startDay, startWrist, eveningOn, eveningHour, eveningMinute, modifiedAt, startAt, startChosen }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        startDay = try c.get(.startDay, ""); startWrist = try c.get(.startWrist, .left)
        eveningOn = try c.get(.eveningOn, true)
        eveningHour = min(23, max(0, try c.get(.eveningHour, 21))); eveningMinute = min(59, max(0, try c.get(.eveningMinute, 0)))
        modifiedAt = try c.get(.modifiedAt, Date(timeIntervalSince1970: 0))
        startAt = try c.get(.startAt, Date(timeIntervalSince1970: 0)); startChosen = try c.get(.startChosen, false)
    }

    /// The two parts merge on their own: the start by the rule above, the reminder by the newest change.
    public static func merged(_ a: Settings, _ b: Settings) -> Settings {
        var out = a
        if b.modifiedAt > a.modifiedAt { out.eveningOn = b.eveningOn; out.eveningHour = b.eveningHour; out.eveningMinute = b.eveningMinute; out.modifiedAt = b.modifiedAt }
        if Settings.startWins(b, over: a) { out.startDay = b.startDay; out.startWrist = b.startWrist; out.startAt = b.startAt; out.startChosen = b.startChosen }
        return out
    }
    static func startWins(_ b: Settings, over a: Settings) -> Bool {
        if !b.started { return false }
        if !a.started { return true }
        if b.startChosen != a.startChosen { return b.startChosen }
        if b.startChosen { return b.startAt > a.startAt || (b.startAt == a.startAt && b.startDay > a.startDay) }
        return b.startAt < a.startAt || (b.startAt == a.startAt && b.startDay < a.startDay)
    }
    public var started: Bool { Day.date(startDay) != nil }
}

// MARK: - The whole file

public struct StopData: Codable, Equatable {
    public static let currentFormat = 1
    public var format: Int
    public var complaints: [Complaint]
    public var catches: [Catch]
    public var evenings: [Evening]
    public var ownRules: [OwnRule]
    public var settings: Settings
    /// Records this version could not read, kept exactly as they were in the file and written back untouched.
    public var unreadableComplaints: [JSONValue]
    public var unreadableCatches: [JSONValue]
    public var unreadableEvenings: [JSONValue]
    public var unreadableOwnRules: [JSONValue]

    public init(complaints: [Complaint] = [], catches: [Catch] = [], evenings: [Evening] = [], ownRules: [OwnRule] = [], settings: Settings = Settings()) {
        format = StopData.currentFormat
        self.complaints = complaints; self.catches = catches; self.evenings = evenings; self.ownRules = ownRules; self.settings = settings
        unreadableComplaints = []; unreadableCatches = []; unreadableEvenings = []; unreadableOwnRules = []
    }
    enum CodingKeys: String, CodingKey { case format, complaints, catches, evenings, ownRules, settings }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1)
        let a: (items: [Complaint], unreadable: [JSONValue]) = try c.lossy(.complaints)
        let b: (items: [Catch], unreadable: [JSONValue]) = try c.lossy(.catches)
        let e: (items: [Evening], unreadable: [JSONValue]) = try c.lossy(.evenings)
        complaints = a.items; unreadableComplaints = a.unreadable
        catches = b.items; unreadableCatches = b.unreadable
        evenings = e.items; unreadableEvenings = e.unreadable
        let r: (items: [OwnRule], unreadable: [JSONValue]) = try c.lossy(.ownRules)
        ownRules = r.items; unreadableOwnRules = r.unreadable
        settings = try c.get(.settings, Settings())
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(max(format, StopData.currentFormat), forKey: .format)
        var a = c.nestedUnkeyedContainer(forKey: .complaints)
        for x in complaints { try a.encode(x) }; for x in unreadableComplaints { try a.encode(x) }
        var b = c.nestedUnkeyedContainer(forKey: .catches)
        for x in catches { try b.encode(x) }; for x in unreadableCatches { try b.encode(x) }
        var v = c.nestedUnkeyedContainer(forKey: .evenings)
        for x in evenings { try v.encode(x) }; for x in unreadableEvenings { try v.encode(x) }
        var r = c.nestedUnkeyedContainer(forKey: .ownRules)
        for x in ownRules { try r.encode(x) }; for x in unreadableOwnRules { try r.encode(x) }
        try c.encode(settings, forKey: .settings)
    }

    /// A file written by a newer version of the app: this version shows it but never writes over it.
    public var isFromNewerVersion: Bool { format > StopData.currentFormat }

    public var liveComplaints: [Complaint] { complaints.filter { !$0.isRemoved }.sorted { $0.at < $1.at } }
    public var liveCatches: [Catch] { catches.filter { !$0.isRemoved }.sorted { $0.at < $1.at } }
    public var liveEvenings: [Evening] { evenings.filter { !$0.isRemoved && !$0.isEmpty } }
    /// His own rules, oldest first.
    public var liveOwnRules: [OwnRule] { ownRules.filter { !$0.isRemoved }.sorted { $0.meta.createdAt < $1.meta.createdAt } }
    public func evening(_ day: String) -> Evening? { evenings.first { $0.id == day && !$0.isRemoved } }

    /// Two copies of the file become one: newest change per record wins; the newest settings win.
    public static func merged(_ a: StopData, _ b: StopData) -> StopData {
        var out = a
        out.format = max(a.format, b.format)
        out.complaints = mergeRecords(a.complaints, b.complaints)
        out.catches = mergeRecords(a.catches, b.catches)
        out.evenings = mergeRecords(a.evenings, b.evenings)
        out.ownRules = mergeRecords(a.ownRules, b.ownRules)
        out.settings = Settings.merged(a.settings, b.settings)
        out.unreadableComplaints = keepOnce(a.unreadableComplaints + b.unreadableComplaints)
        out.unreadableCatches = keepOnce(a.unreadableCatches + b.unreadableCatches)
        out.unreadableEvenings = keepOnce(a.unreadableEvenings + b.unreadableEvenings)
        out.unreadableOwnRules = keepOnce(a.unreadableOwnRules + b.unreadableOwnRules)
        return out
    }
    private static func keepOnce(_ list: [JSONValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for v in list where !out.contains(v) { out.append(v) }
        return out
    }
}
