import XCTest
@testable import StopCore

/// Links in and out: amsstop://, PARAGON's diary line, Walk Through's figure file.
final class LinksTests: XCTestCase {
    func testRoutes() {
        XCTAssertEqual(Route(url: URL(string: "amsstop://complained")!), .complained)
        XCTAssertEqual(Route(url: URL(string: "amsstop://EVENING")!), .evening)
        XCTAssertEqual(Route(url: URL(string: "amsstop://whatever")!), .today)
        XCTAssertNil(Route(url: URL(string: "amswalk://done")!))
    }

    func testParagonDiaryLineGoesToTodayAsANote() throws {
        let p = Rules.Progress(count: 7, longest: 12, freeDays: 30, wrist: .left, caughtToday: 0, complainedToday: 0, stage: .trying, started: true)
        let url = try XCTUnwrap(ParagonLink.url(wentWell: "Asked\nfor help", progress: p))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(url.scheme, "amspara"); XCTAssertEqual(url.host, "capture")
        XCTAssertEqual(items.first { $0.name == "text" }?.value, "Stop Complaining — day 7 of 21: Asked for help")
        XCTAssertEqual(items.first { $0.name == "target" }?.value, "today")
        XCTAssertEqual(items.first { $0.name == "note" }?.value, "1")
    }

    func testWalkThroughFigure() throws {
        let p = Rules.Progress(count: 7, longest: 1, freeDays: 9, wrist: .left, caughtToday: 0, complainedToday: 0, stage: .unaware, started: true)
        let g = WalkGlance(progress: p, eveningDone: true)
        XCTAssertEqual(g.figure, "7 of 21"); XCTAssertEqual(g.line, "Longest run 1 day"); XCTAssertTrue(g.doneToday)
        let json = try XCTUnwrap(String(data: JSONEncoder.app.encode(g), encoding: .utf8))
        XCTAssertTrue(json.contains("\"tile\" : \"complaints\""))
    }
}

final class WhatCountsTests: XCTestCase {
    func testTheCheckNeedsThreeYesesAndOneNoEndsIt() {
        XCTAssertNil(WhatCounts.verdict([true, true]))
        XCTAssertEqual(WhatCounts.verdict([true, true, true]), true)
        XCTAssertEqual(WhatCounts.verdict([true, false]), false)
    }
    func testOwnRulesTravelAndMerge() throws {
        var a = StopData(); a.ownRules = [OwnRule(id: "r1", text: "Weather counts", now: Date(timeIntervalSince1970: 10))]
        var b = a; b.ownRules[0].text = "Weather moaning counts"; b.ownRules[0].meta.modifiedAt = Date(timeIntervalSince1970: 20)
        XCTAssertEqual(StopData.merged(a, b).liveOwnRules.map(\.text), ["Weather moaning counts"])
        let back = try JSONDecoder.app.decode(StopData.self, from: JSONEncoder.app.encode(b))
        XCTAssertEqual(back.liveOwnRules.first?.counts, true)
    }
}
