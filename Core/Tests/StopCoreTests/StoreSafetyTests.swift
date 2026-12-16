import XCTest
@testable import StopCore

/// Nothing is ever lost: tolerant reading, merging between devices, restoring a safety copy.
final class StoreSafetyTests: XCTestCase {
    func testAnUnreadableEntryIsKeptAndWrittenBack() throws {
        let json = #"{"format":1,"complaints":[{"id":"c1","at":"2026-12-01T10:00:00.000Z"},{"id":"c2","at":42}],"catches":[],"evenings":[]}"#
        let d = try JSONDecoder.app.decode(StopData.self, from: Data(json.utf8))
        XCTAssertEqual(d.complaints.count, 1); XCTAssertEqual(d.unreadableComplaints.count, 1)
        let back = try JSONDecoder.app.decode(StopData.self, from: JSONEncoder.app.encode(d))
        XCTAssertEqual(back.unreadableComplaints.count, 1, "the entry this version cannot read is written back untouched")
    }

    func testNewestChangeWinsAndARemovalStaysRemoved() {
        var a = StopData(complaints: [Complaint(id: "c1", at: .stamp, better: "old", now: Date(timeIntervalSince1970: 100))])
        var b = a
        b.complaints[0].better = "new"; b.complaints[0].meta.modifiedAt = Date(timeIntervalSince1970: 200)
        XCTAssertEqual(StopData.merged(a, b).complaints[0].better, "new")
        XCTAssertEqual(StopData.merged(b, a).complaints[0].better, "new")
        a.complaints[0].meta.deletedAt = Date(timeIntervalSince1970: 300); a.complaints[0].meta.modifiedAt = Date(timeIntervalSince1970: 300)
        XCTAssertTrue(StopData.merged(b, a).complaints[0].isRemoved)
    }

    func testTwoDevicesWritingTheSameEveningBecomeOne() {
        let a = StopData(evenings: [Evening(day: "2026-12-16", wentWell: "A", now: Date(timeIntervalSince1970: 100))])
        let b = StopData(evenings: [Evening(day: "2026-12-16", wentWell: "B", now: Date(timeIntervalSince1970: 100))])
        XCTAssertEqual(StopData.merged(a, b).evenings, StopData.merged(b, a).evenings, "a tie is settled the same way on both")
        XCTAssertEqual(StopData.merged(a, b).evenings.count, 1)
    }

    func testAnEmptyNewDeviceHoldsNothing() {
        XCTAssertTrue(StopData().holdsNothing)
        var d = StopData(); d.settings.modifiedAt = .stamp
        XCTAssertFalse(d.holdsNothing)
    }

    func testRestoreHoldsOnEveryDevice() {
        let copy = StopData(complaints: [Complaint(id: "c1", now: Date(timeIntervalSince1970: 100))])
        let current = StopData(complaints: [Complaint(id: "c1", better: "x", now: Date(timeIntervalSince1970: 500)), Complaint(id: "c2")])
        let r = DataGuard.restored(copy: copy, current: current, now: Date.stamp.addingTimeInterval(60))
        XCTAssertEqual(r.removed, 1); XCTAssertEqual(r.broughtBack, 1)
        let merged = StopData.merged(current, r.data)
        XCTAssertEqual(merged.complaints.first { $0.id == "c1" }?.better, "")
        XCTAssertTrue(merged.complaints.first { $0.id == "c2" }!.isRemoved)
    }

    func testPhotosStillUsedAreNeverRemoved() {
        var d = StopData(complaints: [Complaint(photo: "a.jpg")], evenings: [Evening(day: "2026-12-16", photos: ["b.jpg"])])
        d.unreadableEvenings = [.object(["id": .string("2026-12-15"), "photos": .array([.string("c.jpg")])])]
        XCTAssertEqual(Rules.unusedPhotos(files: ["a.jpg", "b.jpg", "c.jpg", "d.jpg"], d), ["d.jpg"])
    }
}
