import Foundation
import CryptoKit
import SwiftUI
import UIKit
import StopCore

/// Where the shared file stands. Nothing is ever written to it before it has been read (or is known not to exist).
enum FileState: Equatable {
    /// Read, or known not to exist: the app works normally.
    case ready
    /// iCloud has not said yet whether a file exists. Every start begins here, for a moment.
    case looking
    /// The file exists but cannot be read right now (not downloaded, device offline, locked).
    case waiting
    /// The file was read but is damaged. Its bytes are parked under Safety copies; a person decides what happens.
    case damaged
}

/// Names and small helpers every part of the storage shares (usable from any thread).
enum StoreFiles {
    static let containerID = "iCloud.com.schabbauer.AMSStopComplaining"
    static let fileName = "stop.json"
    /// This device's own folder, outside iCloud.
    static func localRoot() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AMSStopComplaining")
    }
    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    /// "2026-11-09T13.07.08": a moment that is safe in a file name.
    static func stamp() -> String {
        Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: ".")
    }
}

/// Where the shared folder is (in iCloud when iCloud Drive is on). Known a moment after the start: asking iCloud
/// for its folder can take seconds, so it is never asked on the screen's thread.
struct Place: Equatable {
    let home: URL
    var dataURL: URL { home.appendingPathComponent(StoreFiles.fileName) }
    var copiesURL: URL { home.appendingPathComponent("Safety copies") }
    /// Every photo, one JPEG each, next to the shared file (so it travels through iCloud too).
    var photosURL: URL { home.appendingPathComponent("Photos") }
    var inCloud: Bool { home.path.contains("Mobile Documents") }
}

/// Everything AMS Stop Complaining knows, and the only thing allowed to touch disk.
/// ONE file, `stop.json`, in the Documents folder of the app's iCloud container, merged record by record before
/// every write. This device keeps its own full copy outside iCloud (read first, always written), a safety copy is
/// written each day (60 kept, each read back before it counts), and nothing is ever written over a file that
/// could not be read. The six weaknesses this guards against, as proven in AMS Health Mgt:
///  1. a new device with nothing on it must not write an empty file over the real one (`sharedLoaded`, `holdsNothing`);
///  2. a file that exists but is not downloaded yet is waited for, never replaced (`.waiting`);
///  3. a damaged file is parked untouched and a person decides (`.damaged`, `park`);
///  4. a file from a newer version of the app is never written by this older one (`needsUpdate`);
///  5. two devices writing at the same moment: iCloud's conflict copies are merged in (`conflictCopies`);
///  6. a change of Apple account never merges one account's data into another's iCloud (`accountMark`).
///
/// 🚨 Since 0.2 nothing at the start or in everyday use touches iCloud on the screen's thread. (Only two things a
/// person asks for by hand and waits for still run on the spot: "Make a copy now" and "Put back".) 0.1 asked iCloud for its folder, read the
/// shared file (four times in the first seconds of a start) and wrote it, all on the thread that draws — and the
/// app stood still whenever iCloud was slow to answer. Now: the start reads only this device's own small copy
/// (a local file), and every look at the shared folder and every write of the shared file runs on `io`, one piece
/// at a time (`Disk`). The results come back to the screen's thread, where the same rules as before decide.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = StopData()
    @Published private(set) var fileState: FileState = .looking
    @Published private(set) var safetyCopies: [URL] = []
    /// Copies iCloud had set aside (two devices wrote at the same moment) that this device merged in.
    @Published private(set) var conflictsMerged = 0
    @Published private(set) var lastSynced: Date?
    /// What iCloud says about the shared file right now.
    @Published private(set) var cloudState = ""
    @Published private(set) var syncing = false
    /// Why the last save did not go through; nil once a save works again.
    @Published private(set) var saveProblem: String?
    /// Changes that are on this device but not yet in the shared file.
    @Published private(set) var waitingToShare = false
    /// Where the shared folder is; nil for the first moment of a start.
    @Published private(set) var place: Place?
    /// Looking has gone on long enough to say so (a start normally knows within a moment).
    @Published private var lookingLong = false

    /// Launch argument `-demo`: invented sample data in a fresh temporary folder, never iCloud.
    nonisolated static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    /// Launch argument `-uiTesting`: empty data in a fresh temporary folder, never iCloud.
    nonisolated static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    let isTestRun: Bool
    /// This device's own full copy, outside iCloud. Read first at every start and written at every save, so the app
    /// opens at once and works offline even when iCloud has moved the shared file off the device.
    private let localURL: URL
    private let defaults: UserDefaults
    /// The shared folder's files. Only ever used on `io`.
    private let disk: Disk
    /// All work on the shared folder, one piece at a time, never on the screen's thread.
    private let io = DispatchQueue(label: "com.schabbauer.AMSStopComplaining.files", qos: .userInitiated)
    private var saveWork: Task<Void, Never>?
    private var retryWork: Task<Void, Never>?
    /// True once the shared file has been read or is known not to exist. Until then saves go to this device only.
    private var sharedLoaded = false
    private var startedLooking = Date()
    private let startedAt = Date()
    private var screenShown = false
    /// True when this device was last used with another Apple account: its old local copy was set aside.
    private(set) var accountChanged = false

    var needsUpdate: Bool { data.isFromNewerVersion }
    var inCloud: Bool { place?.inCloud ?? false }
    var photosURL: URL? { place?.photosURL }
    /// The iCloud line in Settings.
    var cloudLine: String {
        guard let place else { return "Looking …" }
        return place.inCloud ? cloudState : "Off — saved on this iPhone only"
    }

    init() {
        isTestRun = Store.isDemo || Store.isUITesting
        let args = ProcessInfo.processInfo.arguments
        let d: UserDefaults = isTestRun ? (UserDefaults(suiteName: "AMSStopComplaining-Test") ?? .standard) : .standard
        if isTestRun { d.removePersistentDomain(forName: "AMSStopComplaining-Test") }
        defaults = d
        let fm = FileManager.default
        // Tests: a fresh temporary folder, or with `-testHome <name>` the same one again (what a first run wrote
        // is read back by the next run).
        var testHome: URL?
        if isTestRun {
            let name = args.firstIndex(of: "-testHome").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? UUID().uuidString
            testHome = fm.temporaryDirectory.appendingPathComponent("AMSStopComplaining-Test-\(name)")
        }
        let localDir = testHome ?? StoreFiles.localRoot()
        try? fm.createDirectory(at: localDir, withIntermediateDirectories: true)
        let local = localDir.appendingPathComponent("stop-local.json")
        localURL = local
        // 1. What this device itself last knew, also everything typed while iCloud was off or out of reach.
        //    Only for the SAME Apple account: after a change of account the old copy is set aside, never merged.
        //    A small local file: read here, at once, so the first screen already shows the real days.
        var changed = false
        var own: StopData?
        if !isTestRun {
            let account = Store.accountMark()
            let last = d.string(forKey: "accountMark")
            if let account, let last, account != last {
                if fm.fileExists(atPath: local.path) {
                    try? fm.moveItem(at: local, to: localDir.appendingPathComponent("From another iCloud account " + StoreFiles.stamp() + " " + local.lastPathComponent))
                }
                changed = true
                // Remembered until the first look has set the offline file aside too: if the app is stopped
                // before that, the next start still knows (it would otherwise see "same account" and merge it).
                d.set(true, forKey: Store.accountChangeOpen)
            } else {
                // The own copy of the account before was set aside at the start before this one; only the offline
                // file is still to do. The own copy that is here now belongs to this account: read as always.
                if d.bool(forKey: Store.accountChangeOpen) { changed = true }
                if let raw = try? Data(contentsOf: local) { own = try? JSONDecoder.app.decode(StopData.self, from: raw) }
            }
            if let account { d.set(account, forKey: "accountMark") }
        }
        disk = Disk(testHome: testHome, localDir: localDir, accountChanged: changed)
        accountChanged = changed
        if let own { data = StopData.merged(data, own) }
        // No first-start seed: a real first start is EMPTY. Only `-demo` fills the (temporary) data with the sample.
        // `-empty` shows the very first start. The demo's photos are drawn into the (temporary) Photos folder.
        if Store.isDemo, let testHome {
            data = args.contains("-empty") ? StopData() : StopData.sample(now: Date(), photos: DemoPhotos.write(to: Place(home: testHome).photosURL))
        }
        if isTestRun && args.contains("-needsUpdate") { data.format = StopData.currentFormat + 1 }
        if isTestRun && args.contains("-saveProblem") { saveProblem = "The file could not be written." }
        if !isTestRun {
            StartLog.shared.begin(device: UIDevice.current.model + " " + (UIDevice.current.identifierForVendor?.uuidString.prefix(4) ?? "----"))
            StallWatch.shared.start()
        }
        // Another device's save shows up here by itself: the watcher says so, and the store looks again.
        disk.onChange = { [weak self] in Task { @MainActor in self?.requestLoad() } }
        // 2. The shared file — in the background. The screen is already there.
        load()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if let self, self.fileState == .looking {
                self.lookingLong = true
                if !self.firstLookDone, !self.isTestRun { StartLog.shared.note("🚨 iCloud has not answered 3 s after the start.", notable: true) }
            }
        }
    }

    private static let accountChangeOpen = "accountChangeOpen"

    /// A short mark of the Apple account iCloud is signed in to (nil when signed out or iCloud Drive is off).
    /// (Apple: this token is safe to ask for on the screen's thread; it answers at once.)
    private static func accountMark() -> String? {
        guard let token = FileManager.default.ubiquityIdentityToken,
              let bytes = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: false) else { return nil }
        return String(StoreFiles.sha256(bytes).prefix(16))
    }

    // MARK: Load

    private var loading = false
    private var loadAgain = false
    private var firstLookDone = false
    /// Things to do once the look now running (or the one after it, when another is already asked for) is in.
    private var afterLook: [() -> Void] = []

    /// Looks at the shared folder in the background and takes in what it finds. Asked again while a look is
    /// running: one more look follows, however often it was asked.
    func load(then: (() -> Void)? = nil) {
        if let then { afterLook.append(then) }
        if loading { loadAgain = true; return }
        loading = true
        let disk = self.disk
        io.async { [weak self] in
            let found = disk.look()
            Task { @MainActor in self?.apply(found) }
        }
    }

    private var loadSoon: Task<Void, Never>?
    /// The watcher saw a change. iCloud reports one change in several steps: they become one look.
    private func requestLoad() {
        guard loadSoon == nil else { return }
        loadSoon = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self else { return }
            self.loadSoon = nil
            self.load()
        }
    }

    private func setData(_ new: StopData) { if new != data { data = new } }
    private func setState(_ new: FileState) {
        if new != fileState { fileState = new }
        if new != .looking, lookingLong { lookingLong = false }
    }

    /// What a look found, taken in on the screen's thread. The rules are the same as in 0.1.
    private func apply(_ r: Disk.Look) {
        if place != r.place { place = r.place }
        // A file written while iCloud was off (first look only): merged like any other copy of this device.
        if let offline = r.offline { setData(StopData.merged(data, offline)) }
        switch r.found {
        case .read(let shared):
            sharedFileRead = true
            // Merge, never a blind replace: anything this device changed that is not saved yet stays.
            // After an empty start the shared file's settings (the real start day and wrist) win over a start made here meanwhile.
            startedEmpty = false     // the settings merge itself keeps the real start (Settings.merged)
            setData(StopData.merged(data, shared))
            if lastSynced.map({ Date().timeIntervalSince($0) > 30 }) ?? true { lastSynced = Date() }
            let first = !sharedLoaded
            sharedLoaded = true
            setState(.ready)
            if first || waitingToShare { scheduleSave() }
        case .damaged:
            // Its bytes are parked under Safety copies already.
            if !sharedLoaded { setState(.damaged) }
        case .unreadable:
            if !sharedLoaded { setState(.waiting) }
        case .absent:
            if sharedLoaded { break }
            if !r.place.inCloud || isTestRun {
                sharedLoaded = true; setState(.ready)
                if waitingToShare { scheduleSave() }      // something was saved here before this first look
            } else if data.holdsNothing {
                // A device with nothing on it. Going on is safe: a device holding nothing never writes (`saveNow`),
                // every later save merges with the shared file when it turns up, and the watcher keeps looking.
                // So: ready once iCloud has listed the folder, or after 10 seconds.
                if r.listKnown || Date().timeIntervalSince(startedLooking) > 10 {
                    sharedLoaded = true; setState(.ready)
                    // Ready for the screens, but nothing is written until iCloud has said what exists (see Disk.write).
                    startedEmpty = true
                } else {
                    setState(.looking)
                    scheduleLookAgain()
                }
            } else if r.listKnown || Date().timeIntervalSince(startedLooking) > 45 {
                // This device HOLDS records and iCloud lists no file: writing them cannot destroy anything.
                sharedLoaded = true; setState(.ready)
                scheduleSave()
            } else {
                setState(.looking)
                scheduleLookAgain()
            }
        }
        // Copies iCloud had set aside (two devices wrote at the same moment): merged in, kept on this device at
        // once (they are already cleared from iCloud's list), then written to the shared file.
        if !r.conflicts.isEmpty {
            var merged = data
            for other in r.conflicts { merged = StopData.merged(merged, other.data) }
            if merged != data { conflictsMerged += r.conflicts.count; data = merged }
            // Always written on: the copy set aside may be THIS device's own save that lost — then memory already
            // holds it and only the shared file lacks it. (A write that adds nothing writes nothing.)
            scheduleSave()
            // Cleared from iCloud's list only once they are safe in this iPhone's own copy (a copy this version
            // cannot keep — data from a newer version, or a full disk — stays in iCloud's list).
            if writeLocal() {
                let marks = r.conflicts.map(\.mark)
                let disk = self.disk
                io.async { disk.clearConflicts(marks) }
            }
        }
        if safetyCopies != r.copies { safetyCopies = r.copies }
        if cloudState != r.cloudState { cloudState = r.cloudState }
        if !firstLookDone {
            firstLookDone = true
            // The look has set the offline file aside — it can only do so with the iCloud folder there.
            if accountChanged, r.place.inCloud { defaults.removeObject(forKey: Store.accountChangeOpen) }
            if isTestRun && ProcessInfo.processInfo.arguments.contains("-waitingForCloud") { setState(.waiting); sharedLoaded = false }
            StartLog.shared.firstLook(r.times, state: "\(fileState)", after: Date().timeIntervalSince(startedLooking), home: r.place.inCloud ? r.place.home : nil)
        }
        loading = false
        if loadAgain {
            loadAgain = false
            load()
        } else {
            let todo = afterLook
            afterLook = []
            for t in todo { t() }
        }
    }

    private var lookAgain: Task<Void, Never>?
    /// This device went on without having read the shared file (it held nothing). Until iCloud has listed its folder,
    /// nothing is written: a start made here must never replace the real start day.
    private var startedEmpty = false
    /// While looking, looks once more after 11 seconds (no iCloud event may come when there is no file at all).
    private func scheduleLookAgain() {
        guard lookAgain == nil else { return }
        lookAgain = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 11_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.lookAgain = nil
            if self.fileState == .looking { self.load() }
        }
    }

    /// The person says there is nothing from before (only offered after iCloud has had its time to answer).
    /// A save still merges with the shared file if it turns up and never writes a file that holds nothing.
    func startWithoutWaiting() {
        guard fileState == .looking, place != nil else { return }
        sharedLoaded = true
        setState(.ready)
        if waitingToShare { scheduleSave() }
    }

    /// The shared file is damaged and the person chose to go on with what this device holds.
    func keepThisDevice() {
        guard fileState == .damaged else { return }
        sharedLoaded = true
        setState(.ready)
        saveNow()
    }

    /// One plain line for the first screen when something about saving needs saying; nil when all is well.
    var storageNotice: String? {
        switch fileState {
        case .looking: return lookingLong ? "iCloud has not answered yet. What you change is saved on this iPhone and sent on as soon as it does." : nil
        case .waiting: return "Waiting for iCloud: your data exists but has not been fetched to this device yet. What you change is saved here and sent on as soon as the file can be read."
        case .damaged: return "The shared file could not be read. It is kept untouched under Safety copies. What you change is saved on this device until you restore a copy."
        case .ready:
            if needsUpdate { return "A newer version of the app saved your data. Update this device first." }
            if !inCloud && !isTestRun { return "Saved on this device only: iCloud Drive is not on for the app." }
            if accountChanged { return "This device changed iCloud account. What it held for the previous account is set aside and was not moved over." }
            if data.counts.unreadable > 0 { return "\(data.counts.unreadable) entries in the file could not be read. They stay untouched in the file and are not shown." }
            if waitingToShare { return "Changes are waiting to be sent to iCloud." }
            return nil
        }
    }

    /// Asks iCloud (in the background) what it says about the shared file.
    private func refreshCloudState() {
        let disk = self.disk
        io.async { [weak self] in
            let text = disk.cloudStateNow()
            Task { @MainActor in if let self, self.cloudState != text { self.cloudState = text } }
        }
    }

    /// Fetch the newest version, merge it in, write the result back.
    func syncNow() {
        guard !syncing else { return }
        syncing = true
        saveWork?.cancel()
        if savePending { writeLocal() }      // what was about to be saved is on this iPhone before the wait begins
        let disk = self.disk
        io.async { [weak self] in
            disk.fetchNewest()
            Task { @MainActor in
                guard let self else { return }
                self.load { [weak self] in
                    guard let self else { return }
                    self.saveNow()
                    if self.writing { self.syncWaitsForWrite = true } else { self.syncing = false }
                }
            }
        }
    }

    // MARK: Save

    private var savePending = false
    private var writing = false
    private var writeAgain = false
    func scheduleSave() {
        savePending = true
        saveWork?.cancel()
        saveWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes this device's own copy at once (a small local file), then — in the background — the shared file:
    /// merged with what is there, and never over a file that exists but could not be read.
    func saveNow() {
        savePending = false
        writeLocal()
        guard sharedLoaded else { if !waitingToShare { waitingToShare = true }; refreshCloudState(); return }
        // A file that holds nothing is never written: it could only ever replace something.
        guard !data.holdsNothing else { refreshCloudState(); return }
        // One write at a time. What changed meanwhile is written right after.
        if writing { writeAgain = true; return }
        writing = true
        watchWrite()
        let snapshot = data
        let empty = startedEmpty
        let disk = self.disk
        // The app may leave the screen right now: iOS is asked for the moment the write needs.
        let hold = BackgroundHold("Save to iCloud")
        io.async { [weak self] in
            let result = disk.write(snapshot, startedEmpty: empty)
            Task { @MainActor in
                self?.finishWrite(result, wrote: snapshot)
                hold.end()
            }
        }
    }

    /// The background write is done: take in what it merged from the file, and say what happened.
    private func finishWrite(_ r: Disk.Written, wrote snapshot: StopData) {
        writing = false
        // Something may have been changed here while the file was being written: it stays (merged, never replaced).
        func takeIn(_ merged: StopData) { setData(data == snapshot ? merged : StopData.merged(merged, data)) }
        switch r.wrote {
        case .fetchFirst, .blocked:
            // Not an alarm: the change IS stored on this device.
            if !waitingToShare { waitingToShare = true }
            retrySoon()
        case .held(let merged):
            // A file a newer version saved is never written by this older one.
            takeIn(merged)
        case .done(let merged):
            takeIn(merged)
            if waitingToShare { waitingToShare = false }
            writeLocal()
            noteSave(nil)
        case .problem(let why):
            if !waitingToShare { waitingToShare = true }
            retrySoon()
            noteSave(why)
        }
        if safetyCopies != r.copies { safetyCopies = r.copies }
        if cloudState != r.cloudState { cloudState = r.cloudState }
        // Something changed while the file was being written: written right now (not in 0.4 s — the app may be
        // on its way to the background, and this call asks iOS for the moment the next write needs).
        if writeAgain { writeAgain = false; saveWork?.cancel(); saveNow() }
        if syncWaitsForWrite, !writing { syncWaitsForWrite = false; syncing = false }
    }

    /// "Sync now" is over when its write is.
    private var syncWaitsForWrite = false
    private var writeCount = 0
    /// A write that has not come back after 45 seconds (iCloud not answering): say so. The change is on this iPhone.
    private func watchWrite() {
        writeCount += 1
        let mine = writeCount
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 45_000_000_000)
            guard let self, self.writing, self.writeCount == mine else { return }
            if !self.waitingToShare { self.waitingToShare = true }
            StartLog.shared.note("🚨 A write of the shared file has not come back after 45 s.", notable: true)
        }
    }

    /// True when this iPhone's own copy was really written.
    @discardableResult
    private func writeLocal() -> Bool {
        guard !isTestRun, !needsUpdate, let bytes = try? JSONEncoder.app.encode(data) else { return false }
        return StallWatch.shared.during("this iPhone's own copy") {
            (try? bytes.write(to: localURL, options: [.atomic, .completeFileProtectionUnlessOpen])) != nil
        }
    }

    private func retrySoon() {
        retryWork?.cancel()
        retryWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            self?.load { [weak self] in
                guard let self, self.waitingToShare else { return }
                self.saveWork?.cancel()
                self.saveNow()
            }
        }
    }

    private func noteSave(_ problem: String?) {
        if isTestRun && ProcessInfo.processInfo.arguments.contains("-saveProblem") { return }
        if saveProblem != problem { saveProblem = problem }
    }

    // MARK: Safety copies, each one read back before it counts

    /// A copy made by hand (Settings) or before a restore. A person asked for it and waits for the answer.
    @discardableResult
    func writeCopy(named: String? = nil) -> Bool {
        guard let place, !needsUpdate else { return false }
        let ok = Copies.write(data, to: place.copiesURL.appendingPathComponent((named ?? "Copy") + " " + StoreFiles.stamp() + ".json"))
        safetyCopies = Copies.list(place.copiesURL)
        return ok
    }

    func refreshCopies() {
        guard let place else { return }
        io.async { [weak self] in
            let list = Copies.list(place.copiesURL)
            Task { @MainActor in if let self, self.safetyCopies != list { self.safetyCopies = list } }
        }
    }

    /// What a copy holds, without restoring it (nil when it cannot be read).
    func peek(_ url: URL) -> StopData? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder.app.decode(StopData.self, from: $0) }
    }

    /// Puts everything back as it was in the copy, after keeping a copy of now. The restored records are stamped
    /// "now" so they hold on every device; what exists now but not in the copy is removed with a tombstone.
    @discardableResult
    func restore(from url: URL) -> Bool {
        guard Copies.isOnDevice(url) else { try? FileManager.default.startDownloadingUbiquitousItem(at: url); return false }
        guard !needsUpdate, let incoming = peek(url), !incoming.isFromNewerVersion else { return false }
        if !data.isEmpty, !writeCopy(named: "Before restore") { return false }
        data = DataGuard.restored(copy: incoming, current: data).data
        if fileState == .damaged { sharedLoaded = true; setState(.ready) }     // the person chose what the file shall hold
        saveNow()
        return true
    }

    // MARK: Changes, the only way in

    /// Applies a change, saves (debounced) and merges with what is on disk.
    func update(_ change: (inout StopData) -> Void) {
        guard !needsUpdate else { return }
        change(&data)
        scheduleSave()
    }

    func save<T: Record>(_ record: T, in path: WritableKeyPath<StopData, [T]>) {
        var r = record; r.meta.modifiedAt = .stamp
        update { upsert(&$0[keyPath: path], r) }
    }
    /// Removes a record with a tombstone, so the removal reaches the other devices too.
    func remove<T: Record>(_ id: String, in path: WritableKeyPath<StopData, [T]>) {
        update { d in
            guard let i = d[keyPath: path].firstIndex(where: { $0.id == id }) else { return }
            let now = Date.stamp
            d[keyPath: path][i].meta.deletedAt = now; d[keyPath: path][i].meta.modifiedAt = now
        }
    }
    /// The first start on this device. Stamped as the OLDEST possible change, so a real start made on another
    /// device always wins when its file arrives later (also through an iCloud conflict copy) — a new phone never
    /// resets the real start day. With no other start anywhere, this one simply holds.
    func setFirstStart(day: String, wrist: Wrist) {
        update { $0.settings.startDay = day; $0.settings.startWrist = wrist; $0.settings.startAt = .stamp; $0.settings.startChosen = false }
    }
    /// A start chosen on purpose (Change start day, Start over): beats every first start, the newest one wins.
    func chooseStart(day: String, wrist: Wrist) {
        update { $0.settings.startDay = day; $0.settings.startWrist = wrist; $0.settings.startAt = .stamp; $0.settings.startChosen = true }
    }
    /// The reminder part of the settings (the start is never touched here).
    func setReminder(_ change: (inout Settings) -> Void) {
        update { s in
            let start = (s.settings.startDay, s.settings.startWrist, s.settings.startAt, s.settings.startChosen)
            change(&s.settings)
            (s.settings.startDay, s.settings.startWrist, s.settings.startAt, s.settings.startChosen) = start
            s.settings.modifiedAt = .stamp
        }
    }
    /// The app leaves the screen: write now instead of in 0.4 s (it may be stopped before then) — only when
    /// something is waiting to be written. This iPhone's own copy is written before this returns.
    func flush() {
        guard savePending || waitingToShare else { return }
        saveWork?.cancel()
        saveNow()
    }

    // MARK: In front, in the back

    /// The first screen is drawn (for the start log).
    func firstScreenShown() {
        guard !screenShown else { return }
        screenShown = true
        if !isTestRun { StartLog.shared.reachedScreen(after: Date().timeIntervalSince(startedAt)) }
    }

    /// The app is in front again: listen for other devices' saves again, and look.
    func cameToFront() {
        let disk = self.disk
        io.async { disk.listen(true) }
        load()
    }
    /// The app is in the background: stop listening. (Apple: an app must not keep listening to a file while it
    /// is not running — iCloud would wait for its answer.) What was to be written is written first.
    func wentToBack() {
        let disk = self.disk
        io.async { disk.listen(false) }
        StartLog.shared.share()
    }

    /// This device has read the real shared file (not only started empty while iCloud was still quiet).
    var hasReadSharedFile: Bool { sharedFileRead || (sharedLoaded && (!inCloud || isTestRun)) }
    /// The shared iCloud file was really read at least once (not only "went on without it").
    private var sharedFileRead = false
}

/// Asks iOS for a moment more when the app leaves the screen while a save is on its way.
@MainActor
final class BackgroundHold {
    private var id = UIBackgroundTaskIdentifier.invalid
    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }
    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Insert or replace by id.
private func upsert<T: Record>(_ list: inout [T], _ record: T) {
    if let i = list.firstIndex(where: { $0.id == record.id }) { list[i] = record } else { list.append(record) }
}

// MARK: - The shared folder, off the screen's thread

/// Every touch of the shared folder: asking iCloud where it is, reading and writing the shared file, iCloud's
/// conflict copies, the safety copies. Used ONLY on the store's file queue — never on the screen's thread, because
/// each of these can wait for iCloud. A read gives up after 20 seconds and a write after 30 (the next try comes
/// by itself), so one slow answer never holds up the ones after it for good.
final class Disk: @unchecked Sendable {
    /// What a look at the shared file can find. (A damaged file's bytes are parked before this is handed on.)
    enum Found { case read(StopData), damaged, unreadable, absent }

    struct Look {
        var place: Place
        var found: Found
        /// A file written while iCloud was off, found next to this device's own copy (first look only).
        var offline: StopData?
        /// Copies iCloud had set aside (two devices wrote at the same moment), each with the fingerprint of its
        /// bytes. They stay in iCloud's list until the store has kept them (`clearConflicts`).
        var conflicts: [(data: StopData, mark: String)]
        var copies: [URL]
        var cloudState: String
        /// iCloud has answered what exists in the app's folder.
        var listKnown: Bool
        /// How long each piece took, for the start log.
        var times: [(String, TimeInterval)]
    }

    enum Wrote {
        /// iCloud has the file (or a newer version) and it is not on this device yet: fetch first, write later.
        case fetchFirst
        /// The file is there but could not be read, or iCloud did not answer in time.
        case blocked
        /// A newer version of the app wrote the file: not written. Holds what the file and this device know together.
        case held(StopData)
        case done(StopData)
        case problem(String)
    }
    struct Written { var wrote: Wrote; var copies: [URL]; var cloudState: String }

    /// Called (on any thread) when the shared file changed: another device's save arrived.
    var onChange: @Sendable () -> Void = {}

    private let testHome: URL?
    private let localDir: URL
    private let accountChanged: Bool
    private var place: Place?
    private var watcher: FileWatcher?
    private var firstLook = true
    private var lastFetchAsk = Date.distantPast
    private var lastConflictFetch = Date.distantPast
    private var times: [(String, TimeInterval)] = []

    init(testHome: URL?, localDir: URL, accountChanged: Bool) {
        self.testHome = testHome; self.localDir = localDir; self.accountChanged = accountChanged
    }

    /// Where the shared folder is. Asked of iCloud once per start — this is the call that can take seconds.
    private func resolve() -> Place {
        if let place { return place }
        let fm = FileManager.default
        let t = Date()
        let home: URL
        if let testHome { home = testHome }
        else if let cloud = fm.url(forUbiquityContainerIdentifier: StoreFiles.containerID) { home = cloud.appendingPathComponent("Documents") }
        else { home = localDir }
        let p = Place(home: home)
        for dir in [p.home, p.photosURL, p.copiesURL] { try? fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        // Live updates: another device's save shows up here by itself. (Not for tests.)
        if testHome == nil {
            let changed = onChange
            watcher = FileWatcher(url: p.dataURL) { changed() }
        }
        place = p
        times.append(("iCloud folder", Date().timeIntervalSince(t)))
        return p
    }

    /// Listen for other devices' saves (app in front) or stop (app in the background).
    func listen(_ on: Bool) {
        _ = resolve()
        if on { watcher?.resume() } else { watcher?.pause() }
    }

    // MARK: Looking

    func look() -> Look {
        let p = resolve()
        let fm = FileManager.default
        var offline: StopData?
        if firstLook {
            firstLook = false
            // A file written while iCloud was off sits next to this device's own copy. In iCloud now: merge it in
            // (same account) or set it aside (another account). Not in iCloud: it IS the shared file, read below.
            let off = localDir.appendingPathComponent(StoreFiles.fileName)
            if testHome == nil, off.standardizedFileURL.path != p.dataURL.standardizedFileURL.path, fm.fileExists(atPath: off.path) {
                if accountChanged {
                    try? fm.moveItem(at: off, to: localDir.appendingPathComponent("From another iCloud account " + StoreFiles.stamp() + " " + off.lastPathComponent))
                } else if let raw = try? Data(contentsOf: off) {
                    offline = try? JSONDecoder.app.decode(StopData.self, from: raw)
                }
            }
        }
        let t = Date()
        let found = readShared(p)
        times.append(("reading the file", Date().timeIntervalSince(t)))
        let conflicts = conflictCopies(p)
        let look = Look(place: p, found: found, offline: offline, conflicts: conflicts, copies: Copies.list(p.copiesURL),
                        cloudState: cloudState(p), listKnown: watcher?.cloudListIsKnown == true, times: times)
        times = []
        return look
    }

    private func standIn(_ p: Place) -> URL {
        p.home.appendingPathComponent("." + StoreFiles.fileName + ".icloud")
    }

    /// True when the shared file is on this device in its newest version (or we are not in iCloud at all).
    private func isCurrent(_ p: Place) -> Bool {
        guard p.inCloud else { return true }
        guard let v = try? p.dataURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]), let status = v.ubiquitousItemDownloadingStatus else { return true }
        return status == .current
    }

    /// Asks iCloud to bring the file — at most every 10 seconds. (0.1 asked at every look and at every word from
    /// iCloud; each ask can make iCloud speak again, which made the next look: a loop.)
    private func fetch(_ p: Place) {
        guard p.inCloud, Date().timeIntervalSince(lastFetchAsk) > 10 else { return }
        lastFetchAsk = Date()
        try? FileManager.default.startDownloadingUbiquitousItem(at: p.dataURL)
    }

    private func readShared(_ p: Place) -> Found {
        let fm = FileManager.default
        if !fm.fileExists(atPath: p.dataURL.path) {
            // Not on this device. In iCloud (a stand-in file, or iCloud's own list says so)? Then: wait.
            fetch(p)
            return (p.inCloud && (fm.fileExists(atPath: standIn(p).path) || watcher?.cloudHasFile == true)) ? .unreadable : .absent
        }
        // There, but iCloud still has to fetch the content: come back when it has (the watcher says so).
        guard isCurrent(p) else { fetch(p); return .unreadable }
        var found = Found.unreadable
        let err = coordinate(p.dataURL, writing: false, limit: 20) { url in
            guard let raw = try? Data(contentsOf: url) else { return }
            if raw.isEmpty { found = .absent; return }
            if let d = try? JSONDecoder.app.decode(StopData.self, from: raw) { found = .read(d) } else { self.park(raw, p); found = .damaged }
        }
        return err == nil ? found : .unreadable
    }

    /// One coordinated read or write of the shared file, given up after `limit` seconds (iCloud not answering must
    /// never hold the file queue for good). Made with the watcher as its presenter, so the app does not wake
    /// itself up with its own writes.
    private func coordinate(_ url: URL, writing: Bool, limit: TimeInterval, _ body: (URL) -> Void) -> NSError? {
        let c = NSFileCoordinator(filePresenter: watcher)
        let giveUp = DispatchWorkItem { c.cancel() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + limit, execute: giveUp)
        var err: NSError?
        if writing { c.coordinate(writingItemAt: url, options: .forMerging, error: &err, byAccessor: body) }
        else { c.coordinate(readingItemAt: url, options: [.withoutChanges], error: &err, byAccessor: body) }
        giveUp.cancel()
        return err
    }

    /// Parks bytes that could not be read, once per content (named by their fingerprint, so they never pile up).
    private func park(_ raw: Data, _ p: Place) {
        let url = p.copiesURL.appendingPathComponent("Could not be read " + StoreFiles.sha256(raw).prefix(8) + ".json")
        if !FileManager.default.fileExists(atPath: url.path) { try? raw.write(to: url, options: .atomic) }
    }

    /// When two devices write at the same moment, iCloud keeps one write as the file and sets the other aside
    /// as a "conflict copy" nobody sees. Every copy set aside is read here; the store merges them in, keeps them
    /// on this device and only then has them cleared (`clearConflicts`) — stopped in between, they are read again.
    private func conflictCopies(_ p: Place) -> [(data: StopData, mark: String)] {
        guard testHome == nil, p.inCloud else { return [] }
        var out: [(data: StopData, mark: String)] = []
        for v in NSFileVersion.unresolvedConflictVersionsOfItem(at: p.dataURL) ?? [] {
            var raw: Data?
            if v.hasLocalContents { raw = try? Data(contentsOf: v.url) }
            else if Date().timeIntervalSince(lastConflictFetch) > 60 {
                // Not on this device yet: asked of iCloud, at most once a minute and for 15 seconds at most.
                lastConflictFetch = Date()
                _ = coordinate(v.url, writing: false, limit: 15) { raw = try? Data(contentsOf: $0) }
            }
            guard let raw else { continue }
            if let other = try? JSONDecoder.app.decode(StopData.self, from: raw) { out.append((other, StoreFiles.sha256(raw))) }
            else if !raw.isEmpty {
                // Cannot be read: its bytes are parked under Safety copies, then it may go.
                park(raw, p)
                v.isResolved = true
                try? v.remove()
            }
        }
        return out
    }

    /// The store has merged these copies and kept them on this device: now they may leave iCloud's list.
    /// Only the very copies that were merged (by the fingerprint of their bytes); one that arrived since stays.
    func clearConflicts(_ marks: [String]) {
        let p = resolve()
        guard testHome == nil, p.inCloud, !marks.isEmpty else { return }
        for v in NSFileVersion.unresolvedConflictVersionsOfItem(at: p.dataURL) ?? [] {
            guard v.hasLocalContents, let raw = try? Data(contentsOf: v.url), marks.contains(StoreFiles.sha256(raw)) else { continue }
            v.isResolved = true
            try? v.remove()
        }
    }

    func cloudStateNow() -> String { cloudState(resolve()) }

    private func cloudState(_ p: Place) -> String {
        guard p.inCloud else { return "Not in iCloud: turn on iCloud Drive for the app on every device" }
        let keys: Set<URLResourceKey> = [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey, .ubiquitousItemIsUploadingKey,
                                         .ubiquitousItemIsUploadedKey, .ubiquitousItemDownloadingErrorKey, .ubiquitousItemUploadingErrorKey]
        guard let v = try? p.dataURL.resourceValues(forKeys: keys) else { return "No shared file yet" }
        if let e = v.ubiquitousItemUploadingError { return "Upload failed: \(e.localizedDescription)" }
        if let e = v.ubiquitousItemDownloadingError { return "Download failed: \(e.localizedDescription)" }
        if v.ubiquitousItemIsDownloading == true { return "Downloading…" }
        if v.ubiquitousItemIsUploading == true { return "Uploading…" }
        if let s = v.ubiquitousItemDownloadingStatus, s != .current { return "A newer version is waiting in iCloud" }
        if v.ubiquitousItemIsUploaded == false { return "Waiting to upload" }
        return "Up to date"
    }

    /// "Sync now": asks for the newest version and gives iCloud up to 10 seconds to bring it.
    func fetchNewest() {
        let p = resolve()
        guard p.inCloud else { return }
        lastFetchAsk = Date()
        try? FileManager.default.startDownloadingUbiquitousItem(at: p.dataURL)
        for _ in 0..<20 {
            let v = try? p.dataURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey])
            if v == nil || (v?.ubiquitousItemIsDownloading != true && (v?.ubiquitousItemDownloadingStatus ?? .current) == .current) { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    // MARK: Writing

    /// Writes the shared file: merged with what is there, never over a file that exists but could not be read,
    /// never a file a newer version saved. Then the day's safety copy.
    func write(_ snapshot: StopData, startedEmpty: Bool) -> Written {
        let p = resolve()
        let fm = FileManager.default
        func out(_ w: Wrote) -> Written { Written(wrote: w, copies: Copies.list(p.copiesURL), cloudState: cloudState(p)) }
        // Not on this device yet, but iCloud has it (or has not said yet, after an empty start): fetch first, write later.
        if p.inCloud, !fm.fileExists(atPath: p.dataURL.path) {
            let cloudHas = fm.fileExists(atPath: standIn(p).path) || watcher?.cloudHasFile == true
            let unknown = startedEmpty && watcher?.cloudListIsKnown != true
            if cloudHas || unknown { fetch(p); return out(.fetchFirst) }
        }
        // iCloud has a newer version that is not on this device yet: fetch it first, write afterwards.
        guard isCurrent(p) else { fetch(p); return out(.fetchFirst) }
        var toWrite = snapshot
        var problem: String?
        var held = false
        var blocked = false
        var same = false
        let t = Date()
        let err = coordinate(p.dataURL, writing: true, limit: 30) { url in
            if fm.fileExists(atPath: url.path) {
                guard let raw = try? Data(contentsOf: url) else { blocked = true; return }   // there, but not readable now
                if let onDisk = try? JSONDecoder.app.decode(StopData.self, from: raw) {
                    toWrite = StopData.merged(onDisk, toWrite)
                    // The file already holds everything this device knows: nothing to write (0.1 wrote the file
                    // again at every start, which made iCloud upload it and report back several times).
                    same = toWrite == onDisk
                } else if !raw.isEmpty {
                    // Damaged since this device last read it. Its bytes are parked first; this device holds everything
                    // from its last good read, so writing is safe.
                    self.park(raw, p)
                }
            }
            // A file a newer version saved is never written by this older one.
            guard toWrite.format <= StopData.currentFormat else { held = true; return }
            if same { return }
            do {
                let bytes = try JSONEncoder.app.encode(toWrite)
                // Proved before it counts: the bytes decode again and hold what is in memory.
                guard DataGuard.bytesHold(bytes, toWrite) else { problem = "The file could not be checked after encoding."; return }
                // Protected the way iCloud expects of a file it has to send and replace also while the iPhone is
                // locked. (0.1 used a stricter lock here; in AMS Beast Mode that kept iCloud from replacing the file.)
                try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch { problem = error.localizedDescription }
        }
        let took = Date().timeIntervalSince(t)
        if took > 1 { StartLog.shared.note(String(format: "Writing the shared file took %.1f s.", took), notable: true) }
        if let err {
            // Given up after 30 seconds: not an alarm, the change is on this device and is tried again.
            if err.domain == NSCocoaErrorDomain && err.code == NSUserCancelledError { blocked = true } else { problem = err.localizedDescription }
        }
        if blocked { return out(.blocked) }
        if held { return out(.held(toWrite)) }
        if problem == nil { setAsideOfflineFile(p) }
        dailySafetyCopy(toWrite, p)
        return out(problem.map { .problem($0) } ?? .done(toWrite))
    }

    /// A file written while iCloud was off has now been merged into the shared file: it is kept as a named copy.
    private func setAsideOfflineFile(_ p: Place) {
        let offline = localDir.appendingPathComponent(StoreFiles.fileName)
        guard testHome == nil, offline.standardizedFileURL.path != p.dataURL.standardizedFileURL.path, FileManager.default.fileExists(atPath: offline.path) else { return }
        try? FileManager.default.moveItem(at: offline, to: p.copiesURL.appendingPathComponent("Saved without iCloud " + StoreFiles.stamp() + ".json"))
    }

    private func dailySafetyCopy(_ data: StopData, _ p: Place) {
        let url = p.copiesURL.appendingPathComponent("Daily " + Day.today + ".json")
        guard !FileManager.default.fileExists(atPath: url.path), !data.isEmpty else { return }
        Copies.write(data, to: url)
    }
}

/// Safety copies: each one read back before it counts.
enum Copies {
    @discardableResult
    static func write(_ data: StopData, to url: URL) -> Bool {
        guard !data.isFromNewerVersion, let payload = try? JSONEncoder.app.encode(data) else { return false }
        try? payload.write(to: url, options: .atomic)
        // Proved: read back, decoded, and the same number of every kind of record.
        guard let back = try? Data(contentsOf: url), DataGuard.bytesHold(back, data) else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        prune(url.deletingLastPathComponent())
        return true
    }

    /// Daily copies: keep 60. Named copies ("Before restore"): keep all.
    static func prune(_ dir: URL) {
        let all = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let old = all.filter { $0.lastPathComponent.hasPrefix("Daily ") }.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(60)
        for u in old { try? FileManager.default.removeItem(at: u) }
    }

    /// False while a copy still has to come from iCloud (reading it would wait).
    static func isOnDevice(_ url: URL) -> Bool {
        guard url.path.contains("Mobile Documents") else { return true }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let status = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus
        return status == nil || status == .current
    }

    /// Newest first.
    static func list(_ dir: URL) -> [URL] {
        func modified(_ u: URL) -> Date? { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }
        return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { (modified($0) ?? .distantPast) > (modified($1) ?? .distantPast) }
    }
}

/// Tells the store when the shared file changes: written by another device through iCloud.
/// Listens only while the app is in front (`resume` / `pause`).
final class FileWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let changed: () -> Void
    private let inCloud: Bool
    /// Made, started and stopped on the screen's thread only (it reports there).
    private var query: NSMetadataQuery?
    private let lock = NSLock()
    private var known = false
    private var has = false
    private var listening = false

    /// True once iCloud has answered what exists in the app's folder.
    var cloudListIsKnown: Bool { lock.lock(); defer { lock.unlock() }; return known }
    /// True when iCloud's list holds the file (whether or not it is on this device).
    var cloudHasFile: Bool { lock.lock(); defer { lock.unlock() }; return has }

    init(url: URL, changed: @escaping () -> Void) {
        presentedItemURL = url
        self.changed = changed
        inCloud = url.path.contains("Mobile Documents")
        super.init()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        resume()
    }

    func resume() {
        lock.lock(); let was = listening; listening = true; lock.unlock()
        guard !was else { return }
        NSFileCoordinator.addFilePresenter(self)
        guard inCloud, let name = presentedItemURL?.lastPathComponent else { return }
        DispatchQueue.main.async {
            if self.query == nil {
                let q = NSMetadataQuery()
                q.searchScopes = [NSMetadataQueryUbiquitousDataScope, NSMetadataQueryUbiquitousDocumentsScope]
                q.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, name)
                NotificationCenter.default.addObserver(self, selector: #selector(self.queryUpdated(_:)), name: .NSMetadataQueryDidUpdate, object: q)
                NotificationCenter.default.addObserver(self, selector: #selector(self.queryUpdated(_:)), name: .NSMetadataQueryDidFinishGathering, object: q)
                self.query = q
            }
            self.query?.start()
        }
    }

    func pause() {
        lock.lock(); let was = listening; listening = false; lock.unlock()
        guard was else { return }
        NSFileCoordinator.removeFilePresenter(self)
        DispatchQueue.main.async { self.query?.stop() }
    }

    func presentedItemDidChange() { changed() }

    @objc private func queryUpdated(_ n: Notification) {
        // Only a finished list says what exists: a list still being gathered (or stopped because the app went to
        // the background) must never read as "iCloud has no file".
        lock.lock(); let on = listening; lock.unlock()
        guard on, let q = query, n.name == .NSMetadataQueryDidFinishGathering || !q.isGathering else { return }
        let count = q.resultCount
        lock.lock(); known = true; has = count > 0; lock.unlock()
        changed()
        // The content often lands a moment after iCloud's list changed: one more look then.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.changed() }
    }
}
