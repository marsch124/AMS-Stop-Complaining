import XCTest
@testable import StopCore

final class GuideTests: XCTestCase {
    func testGuideParts() {
        let ids = Guide.parts.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for p in Guide.parts { XCTAssertTrue((1...5).contains(p.lines.count), p.id) }
        XCTAssertGreaterThanOrEqual(Guide.parts.first { $0.id == "signs" }?.signs.count ?? 0, 10)
        for p in Guide.parts { for c in p.circles { XCTAssertTrue(p.lines.contains { $0.number == c.number }, "\(p.id) circle \(c.number) has a line") } }
    }

    func testNewestChangeIsThisVersion() {
        XCTAssertEqual(ChangeLog.entries.first?.version, Guide.appVersion)
    }
}
