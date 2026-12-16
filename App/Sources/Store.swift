import Foundation
import CryptoKit
import SwiftUI
import StopCore

/// Where the shared file stands. Nothing is ever written to it before it has been read (or is known not to exist).
enum FileState: Equatable {
    /// Read, or known not to exist: the app works normally.
    case ready
    /// iCloud has not said yet whether a file exists.
    case looking
    /// The file exists but cannot be read right now (not downloaded, device offline, locked).
    case waiting
    /// The file was read but is damaged. Its bytes are parked under Safety copies; a person decides what happens.
    case damaged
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
///  5. two devices writing at the same moment: iCloud's conflict copies are merged in (`mergeConflictCopies`);
///  6. a change of Apple account never merges one account's data into another's iCloud (`accountMark`).
@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = StopData()
    @Published private(set) var fileState: FileState = .ready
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

    /// Launch argument `-demo`: invented sample data in a fresh temporary folder, never iCloud.
    static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    /// Launch argument `-uiTesting`: empty data in a fresh temporary folder, never iCloud.
    static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    let isTestRun: Bool
    /// The folder of the shared file (in iCloud when iCloud Drive is on).
    let home: URL
    private let dataURL: URL
    /// This device's own full copy, outside iCloud. Read first at every start and written at every save, so the app
    /// works offline even when iCloud has moved the shared file off the device.
    private let localURL: URL
    let copiesURL: URL
    /// Every photo, one JPEG each, next to the shared file (so it travels through iCloud too).
    let photosURL: URL
    private let defaults: UserDefaults
    /// Made with the watcher as its presenter, so the app does not wake itself up with its own writes.
    private lazy var coordinator = NSFileCoordinator(filePresenter: watcher)
    private var saveWork: Task<Void, Never>?
    private var retryWork: Task<Void, Never>?
    private var watcher: FileWatcher?
    /// True once the shared file has been read or is known not to exist. Until then saves go to this device only.
    private var sharedLoaded = false
    private var startedLooking = Date()
    /// True when this device was last used with another Apple account: its old local copy was set aside.
    private(set) var accountChanged = false

    static let containerID = "iCloud.com.schabbauer.AMSStopComplaining"
    static let fileName = "stop.json"

    /// `root` and `local` are for tests: a "device" with its own local folder, working on an ordinary shared folder.
    init(root: URL? = nil, local: URL? = nil) {
        isTestRun = Store.isDemo || Store.isUITesting
        let d: UserDefaults = isTestRun ? (UserDefaults(suiteName: "AMSStopComplaining-Test") ?? .standard) : .standard
        if isTestRun { d.removePersistentDomain(forName: "AMSStopComplaining-Test") }
        defaults = d
        home = root ?? Store.defaultRoot(freshForTests: isTestRun)
        let fm = FileManager.default
        try? fm.createDirectory(at: home, withIntermediateDirectories: true)
        dataURL = home.appendingPathComponent(Store.fileName)
        let localDir = local ?? ((isTestRun || root != nil) ? home : Store.localRoot())
        try? fm.createDirectory(at: localDir, withIntermediateDirectories: true)
        localURL = localDir.appendingPathComponent("stop-local.json")
        copiesURL = home.appendingPathComponent("Safety copies")
        photosURL = home.appendingPathComponent("Photos")
        try? fm.createDirectory(at: photosURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: copiesURL, withIntermediateDirectories: true)
        // Live updates: another device's save shows up here by itself. (Not for tests and not for a given root.)
        if !isTestRun && root == nil {
            watcher = FileWatcher(url: dataURL) { [weak self] in Task { @MainActor in self?.load() } }
        }
        // 1. What this device itself last knew, also everything typed while iCloud was off or out of reach.
        //    Only for the SAME Apple account: after a change of account the old copy is set aside, never merged.
        if !isTestRun {
            let account = Store.accountMark()
            let last = d.string(forKey: "accountMark")
            if let account, let last, account != last {
                for url in [localURL, localDir.appendingPathComponent(Store.fileName)] where fm.fileExists(atPath: url.path) && url != dataURL {
                    try? fm.moveItem(at: url, to: localDir.appendingPathComponent("From another iCloud account " + Store.stamp() + " " + url.lastPathComponent))
                }
                accountChanged = true
            } else {
                for url in [localURL, localDir.appendingPathComponent(Store.fileName)] where url != dataURL {
                    if let raw = try? Data(contentsOf: url), let own = try? JSONDecoder.app.decode(StopData.self, from: raw) { data = StopData.merged(data, own) }
                }
            }
            if let account { d.set(account, forKey: "accountMark") }
        }
        // 2. The shared file.
        load()
        // No first-start seed: a real first start is EMPTY. Only `-demo` fills the (temporary) data with the sample.
        let args = ProcessInfo.processInfo.arguments
        // `-empty` shows the very first start. The demo's photos are drawn into the (temporary) Photos folder.
        if Store.isDemo { data = args.contains("-empty") ? StopData() : StopData.sample(now: Date(), photos: DemoPhotos.write(to: photosURL)) }
        if isTestRun && args.contains("-needsUpdate") { data.format = StopData.currentFormat + 1 }
        if isTestRun && args.contains("-saveProblem") { saveProblem = "The file could not be written." }
        if isTestRun && args.contains("-waitingForCloud") { fileState = .waiting; sharedLoaded = false }
    }

    var needsUpdate: Bool { data.isFromNewerVersion }
    var iCloudOn: Bool { inCloud }
    var inCloud: Bool { dataURL.path.contains("Mobile Documents") }

    /// A short mark of the Apple account iCloud is signed in to (nil when signed out or iCloud Drive is off).
    private static func accountMark() -> String? {
        guard let token = FileManager.default.ubiquityIdentityToken,
              let bytes = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: false) else { return nil }
        return String(Store.sha256(bytes).prefix(16))
    }
    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// This device's own folder, outside iCloud.
    private static func localRoot() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AMSStopComplaining")
    }

    private static func defaultRoot(freshForTests: Bool) -> URL {
        let fm = FileManager.default
        if freshForTests { return fm.temporaryDirectory.appendingPathComponent("AMSStopComplaining-Test-\(UUID().uuidString)") }
        if let cloud = fm.url(forUbiquityContainerIdentifier: containerID) {
            let dir = cloud.appendingPathComponent("Documents")
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        return localRoot()
    }

    // MARK: Load & save

    /// What a look at the shared file can find.
    private enum Found { case read(StopData), damaged(Data), unreadable, absent }

    /// True when the shared file is on this device in its newest version (or we are not in iCloud at all).
    private var sharedIsLocal: Bool {
        guard inCloud else { return true }
        guard let v = try? dataURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]), let status = v.ubiquitousItemDownloadingStatus else { return true }
        return status == .current
    }

    private func readShared() -> Found {
        let fm = FileManager.default
        if inCloud { try? fm.startDownloadingUbiquitousItem(at: dataURL) }
        let standIn = dataURL.deletingLastPathComponent().appendingPathComponent("." + dataURL.lastPathComponent + ".icloud")
        if !fm.fileExists(atPath: dataURL.path) {
            // Not on this device. In iCloud (a stand-in file, or iCloud's own list says so)? Then: wait.
            return (inCloud && (fm.fileExists(atPath: standIn.path) || watcher?.cloudHasFile == true)) ? .unreadable : .absent
        }
        // There, but iCloud still has to fetch the content: come back when it has (the watcher calls load again).
        guard sharedIsLocal else { return .unreadable }
        var found = Found.unreadable
        var err: NSError?
        coordinator.coordinate(readingItemAt: dataURL, options: [.withoutChanges], error: &err) { url in
            guard let raw = try? Data(contentsOf: url) else { return }
            if raw.isEmpty { found = .absent; return }
            if let d = try? JSONDecoder.app.decode(StopData.self, from: raw) { found = .read(d) } else { found = .damaged(raw) }
        }
        return err == nil ? found : .unreadable
    }

    func load() {
        switch readShared() {
        case .read(let shared):
            sharedFileRead = true
            // Merge, never a blind replace: anything this device changed that is not saved yet stays.
            // After an empty start the shared file's week plan and board win over anything made here meanwhile.
            // After an empty start the shared file's settings (the real start day and wrist) win over a start made here meanwhile.
            startedEmpty = false     // the settings merge itself keeps the real start (Settings.merged)
            data = StopData.merged(data, shared)
            lastSynced = Date()
            let first = !sharedLoaded
            sharedLoaded = true
            fileState = .ready
            if first || waitingToShare { scheduleSave() }
        case .damaged(let raw):
            park(raw)
            if !sharedLoaded { fileState = .damaged }
        case .unreadable:
            if !sharedLoaded { fileState = .waiting }
        case .absent:
            if sharedLoaded { break }
            if !inCloud || isTestRun {
                sharedLoaded = true; fileState = .ready
            } else if data.holdsNothing {
                // A device with nothing on it. 0.1 stayed "looking" here until the person pressed "Start without waiting"
                // (seen on his iPhone and iPad, 8 Dec 2026). Going on is safe: a device holding nothing never writes
                // (`saveNow`), every later save merges with the shared file when it turns up, and the watcher keeps
                // looking. So: ready once iCloud has listed the folder, or after 10 seconds.
                if watcher?.cloudListIsKnown == true || Date().timeIntervalSince(startedLooking) > 10 {
                    sharedLoaded = true; fileState = .ready
                    // Ready for the screens, but nothing is written until iCloud has said what exists (see saveNow).
                    startedEmpty = true
                } else {
                    fileState = .looking
                    scheduleLookAgain()
                }
            } else if watcher?.cloudListIsKnown == true || Date().timeIntervalSince(startedLooking) > 45 {
                // This device HOLDS records and iCloud lists no file: writing them cannot destroy anything.
                sharedLoaded = true; fileState = .ready
                scheduleSave()
            } else {
                fileState = .looking
                scheduleLookAgain()
            }
        }
        mergeConflictCopies()
        refreshCopies()
        refreshCloudState()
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
        guard fileState == .looking else { return }
        sharedLoaded = true
        fileState = .ready
    }

    /// The shared file is damaged and the person chose to go on with what this device holds.
    func keepThisDevice() {
        guard fileState == .damaged else { return }
        sharedLoaded = true
        fileState = .ready
        saveNow()
    }

    /// Parks bytes that could not be read, once per content (named by their fingerprint, so they never pile up).
    private func park(_ raw: Data) {
        let url = copiesURL.appendingPathComponent("Could not be read " + Store.sha256(raw).prefix(8) + ".json")
        if !FileManager.default.fileExists(atPath: url.path) { try? raw.write(to: url, options: .atomic) }
    }

    /// One plain line for the first screen when something about saving needs saying; nil when all is well.
    var storageNotice: String? {
        switch fileState {
        case .looking: return "Looking for your days in iCloud …"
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

    func refreshCloudState() {
        guard inCloud else { cloudState = "Not in iCloud: turn on iCloud Drive for the app on every device"; return }
        let keys: Set<URLResourceKey> = [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey, .ubiquitousItemIsUploadingKey,
                                         .ubiquitousItemIsUploadedKey, .ubiquitousItemDownloadingErrorKey, .ubiquitousItemUploadingErrorKey]
        guard let v = try? dataURL.resourceValues(forKeys: keys) else { cloudState = "No shared file yet"; return }
        if let e = v.ubiquitousItemUploadingError { cloudState = "Upload failed: \(e.localizedDescription)"; return }
        if let e = v.ubiquitousItemDownloadingError { cloudState = "Download failed: \(e.localizedDescription)"; return }
        if v.ubiquitousItemIsDownloading == true { cloudState = "Downloading…"; return }
        if v.ubiquitousItemIsUploading == true { cloudState = "Uploading…"; return }
        if let s = v.ubiquitousItemDownloadingStatus, s != .current { cloudState = "A newer version is waiting in iCloud"; return }
        if v.ubiquitousItemIsUploaded == false { cloudState = "Waiting to upload"; return }
        cloudState = "Up to date"
    }

    private var hasNewestVersion: Bool {
        guard inCloud, let v = try? dataURL.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey]) else { return true }
        return v.ubiquitousItemIsDownloading != true && (v.ubiquitousItemDownloadingStatus ?? .current) == .current
    }

    /// When two devices write at the same moment, iCloud keeps one write as the file and sets the other aside
    /// as a "conflict copy" nobody sees. Every copy set aside is merged in here, then cleared.
    private func mergeConflictCopies() {
        guard !isTestRun, inCloud else { return }
        let copies = NSFileVersion.unresolvedConflictVersionsOfItem(at: dataURL) ?? []
        guard !copies.isEmpty else { return }
        var merged = 0
        for v in copies {
            // A copy that cannot be read NOW (not fetched yet) stays where it is: it is another device's save.
            guard let raw = try? Data(contentsOf: v.url) else { continue }
            if let other = try? JSONDecoder.app.decode(StopData.self, from: raw) {
                data = StopData.merged(data, other)
                merged += 1
            } else if !raw.isEmpty {
                park(raw)
            }
            v.isResolved = true
            try? v.remove()
        }
        if merged > 0 { conflictsMerged += merged; scheduleSave() }
    }

    /// Fetch the newest version, merge it in, write the result back.
    func syncNow() {
        guard !syncing else { return }
        syncing = true
        Task { [weak self] in
            guard let self else { return }
            if inCloud {
                try? FileManager.default.startDownloadingUbiquitousItem(at: dataURL)
                for _ in 0..<20 where !hasNewestVersion {
                    refreshCloudState()
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
            saveWork?.cancel()
            load()
            saveNow()
            lastSynced = Date()
            refreshCloudState()
            syncing = false
        }
    }

    private var savePending = false
    func scheduleSave() {
        savePending = true
        saveWork?.cancel()
        saveWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes this device's own copy (always), then the shared file: merged with what is there, and never over a
    /// file that exists but could not be read.
    func saveNow() {
        savePending = false
        writeLocal()
        guard sharedLoaded else { waitingToShare = true; refreshCloudState(); return }
        // A file that holds nothing is never written: it could only ever replace something.
        guard !data.holdsNothing else { refreshCloudState(); return }
        // Not on this device yet, but iCloud has it (or has not said yet, after an empty start): fetch first, write later.
        if inCloud, !FileManager.default.fileExists(atPath: dataURL.path) {
            let standIn = dataURL.deletingLastPathComponent().appendingPathComponent("." + dataURL.lastPathComponent + ".icloud")
            let cloudHas = FileManager.default.fileExists(atPath: standIn.path) || watcher?.cloudHasFile == true
            let unknown = startedEmpty && watcher?.cloudListIsKnown != true
            if cloudHas || unknown {
                try? FileManager.default.startDownloadingUbiquitousItem(at: dataURL)
                waitingToShare = true; retrySoon(); refreshCloudState(); return
            }
        }
        // iCloud has a newer version that is not on this device yet: fetch it first, write afterwards.
        guard sharedIsLocal else {
            try? FileManager.default.startDownloadingUbiquitousItem(at: dataURL)
            waitingToShare = true; retrySoon(); refreshCloudState(); return
        }
        var toWrite = data
        var err: NSError?
        var problem: String?
        var held = false
        var blocked = false
        let fm = FileManager.default
        coordinator.coordinate(writingItemAt: dataURL, options: .forMerging, error: &err) { url in
            if fm.fileExists(atPath: url.path) {
                guard let raw = try? Data(contentsOf: url) else { blocked = true; return }   // there, but not readable now
                if let onDisk = try? JSONDecoder.app.decode(StopData.self, from: raw) {
                    toWrite = StopData.merged(onDisk, toWrite)
                } else if !raw.isEmpty {
                    // Damaged since this device last read it. Its bytes are parked first; this device holds everything
                    // from its last good read, so writing is safe.
                    park(raw)
                }
            }
            // A file a newer version saved is never written by this older one.
            guard toWrite.format <= StopData.currentFormat else { held = true; return }
            do {
                let bytes = try JSONEncoder.app.encode(toWrite)
                // Proved before it counts: the bytes decode again and hold what is in memory.
                guard DataGuard.bytesHold(bytes, toWrite) else { problem = "The file could not be checked after encoding."; return }
                try bytes.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
            } catch { problem = error.localizedDescription }
        }
        if let err { problem = err.localizedDescription }
        if blocked {
            // Not an alarm: the change IS stored on this device.
            waitingToShare = true
            retrySoon()
            refreshCloudState()
            return
        }
        if held { data = toWrite; refreshCloudState(); return }
        if problem == nil { data = toWrite; waitingToShare = false; writeLocal(); setAsideOfflineFile() } else { waitingToShare = true; retrySoon() }
        noteSave(problem)
        dailySafetyCopy()
        refreshCloudState()
    }

    private func writeLocal() {
        guard !isTestRun, !needsUpdate, localURL != dataURL, let bytes = try? JSONEncoder.app.encode(data) else { return }
        try? bytes.write(to: localURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    /// A file written while iCloud was off has now been merged into the shared file: it is kept as a named copy.
    private func setAsideOfflineFile() {
        let offline = localURL.deletingLastPathComponent().appendingPathComponent(Store.fileName)
        guard offline != dataURL, FileManager.default.fileExists(atPath: offline.path) else { return }
        try? FileManager.default.moveItem(at: offline, to: copiesURL.appendingPathComponent("Saved without iCloud " + Store.stamp() + ".json"))
    }

    private func retrySoon() {
        retryWork?.cancel()
        retryWork = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            self?.load()
            if self?.waitingToShare == true { self?.saveNow() }
        }
    }

    private func noteSave(_ problem: String?) {
        if isTestRun && ProcessInfo.processInfo.arguments.contains("-saveProblem") { return }
        if saveProblem != problem { saveProblem = problem }
    }

    // MARK: Safety copies, each one read back before it counts

    private func dailySafetyCopy() {
        let url = copiesURL.appendingPathComponent("Daily " + Day.today + ".json")
        guard !FileManager.default.fileExists(atPath: url.path), !data.isEmpty else { return }
        writeCopy(to: url)
    }

    @discardableResult
    func writeCopy(named: String? = nil, to target: URL? = nil) -> Bool {
        let url = target ?? copiesURL.appendingPathComponent((named ?? "Copy") + " " + Store.stamp() + ".json")
        guard !needsUpdate, let payload = try? JSONEncoder.app.encode(data) else { return false }
        try? payload.write(to: url, options: .atomic)
        // Proved: read back, decoded, and the same number of every kind of record.
        guard let back = try? Data(contentsOf: url), DataGuard.bytesHold(back, data) else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        pruneCopies()
        refreshCopies()
        return true
    }

    /// "2026-11-09T13.07.08": a moment that is safe in a file name.
    static func stamp() -> String {
        Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: ".")
    }

    /// Daily copies: keep 60. Named copies ("Before restore"): keep all.
    private func pruneCopies() {
        let all = (try? FileManager.default.contentsOfDirectory(at: copiesURL, includingPropertiesForKeys: nil)) ?? []
        let old = all.filter { $0.lastPathComponent.hasPrefix("Daily ") }.sorted { $0.lastPathComponent > $1.lastPathComponent }.dropFirst(60)
        for u in old { try? FileManager.default.removeItem(at: u) }
    }

    func refreshCopies() {
        safetyCopies = ((try? FileManager.default.contentsOfDirectory(at: copiesURL, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { (modified($0) ?? .distantPast) > (modified($1) ?? .distantPast) }
    }
    func modified(_ u: URL) -> Date? { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }

    /// What a copy holds, without restoring it (nil when it cannot be read).
    func peek(_ url: URL) -> StopData? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder.app.decode(StopData.self, from: $0) }
    }

    /// Puts everything back as it was in the copy, after keeping a copy of now. The restored records are stamped
    /// "now" so they hold on every device; what exists now but not in the copy is removed with a tombstone.
    @discardableResult
    func restore(from url: URL) -> Bool {
        guard !needsUpdate, let incoming = peek(url), !incoming.isFromNewerVersion else { return false }
        if !data.isEmpty, !writeCopy(named: "Before restore") { return false }
        data = DataGuard.restored(copy: incoming, current: data).data
        if fileState == .damaged { sharedLoaded = true; fileState = .ready }     // the person chose what the file shall hold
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
    /// something is waiting to be written.
    func flush() {
        guard savePending || waitingToShare else { return }
        saveWork?.cancel()
        saveNow()
    }
    /// This device has read the real shared file (not only started empty while iCloud was still quiet).
    var hasReadSharedFile: Bool { sharedFileRead || (sharedLoaded && (!inCloud || isTestRun)) }
    /// The shared iCloud file was really read at least once (not only "went on without it").
    private var sharedFileRead = false
}

/// Insert or replace by id.
private func upsert<T: Record>(_ list: inout [T], _ record: T) {
    if let i = list.firstIndex(where: { $0.id == record.id }) { list[i] = record } else { list.append(record) }
}

/// Tells the store when the shared file changes: written by another device through iCloud.
final class FileWatcher: NSObject, NSFilePresenter {
    let presentedItemURL: URL?
    let presentedItemOperationQueue = OperationQueue()
    private let changed: () -> Void
    private let query = NSMetadataQuery()
    /// True once iCloud has answered what exists in the app's folder.
    private(set) var cloudListIsKnown = false
    /// True when iCloud's list holds the file (whether or not it is on this device).
    private(set) var cloudHasFile = false

    init(url: URL, changed: @escaping () -> Void) {
        presentedItemURL = url
        self.changed = changed
        super.init()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        NSFileCoordinator.addFilePresenter(self)
        if url.path.contains("Mobile Documents") {
            query.searchScopes = [NSMetadataQueryUbiquitousDataScope, NSMetadataQueryUbiquitousDocumentsScope]
            query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, url.lastPathComponent)
            NotificationCenter.default.addObserver(self, selector: #selector(queryUpdated), name: .NSMetadataQueryDidUpdate, object: query)
            NotificationCenter.default.addObserver(self, selector: #selector(queryUpdated), name: .NSMetadataQueryDidFinishGathering, object: query)
            DispatchQueue.main.async { self.query.start() }
        }
    }
    deinit { NSFileCoordinator.removeFilePresenter(self); query.stop() }
    func presentedItemDidChange() { changed() }
    @objc private func queryUpdated() {
        cloudListIsKnown = true
        cloudHasFile = query.resultCount > 0
        if let url = presentedItemURL { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
        changed()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.changed() }
    }
}
