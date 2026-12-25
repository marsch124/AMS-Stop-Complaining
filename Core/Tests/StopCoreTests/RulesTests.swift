import XCTest
@testable import StopCore

/// The book's rules: the count, the wrist, free days, the longest run, the stages.
final class RulesTests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Stockholm")!; return c }()
    func at(_ day: String, _ hour: Int = 12) -> Date { cal.date(byAdding: .hour, value: hour, to: Day.date(day, calendar: cal)!)! }
    func data(start: String = "2026-12-01", wrist: Wrist = .left, complaints: [Date] = [], catches: [Date] = []) -> StopData {
        StopData(complaints: complaints.map { Complaint(at: $0) }, catches: catches.map { Catch(at: $0) },
                 settings: Settings(startDay: start, startWrist: wrist, modifiedAt: .stamp))
    }

    /// History's marks: today has its own disc and is never drawn as a free day; a ring always means "started again".
    func testTodayHasItsOwnMark() {
        XCTAssertEqual(Rules.mark(.today), Rules.DayMark(disc: .today, ring: false))
        XCTAssertEqual(Rules.mark(.todayRestarted), Rules.DayMark(disc: .today, ring: true))
        XCTAssertEqual(Rules.mark(.free), Rules.DayMark(disc: .free, ring: false))
        XCTAssertEqual(Rules.mark(.restarted), Rules.DayMark(disc: .none, ring: true))
        for s in [Rules.DayState.future, .beforeStart] { XCTAssertEqual(Rules.mark(s), Rules.DayMark(disc: .none, ring: false)) }
    }

    func testTodayNeverCountsUntilItIsOver() {
        let p = Rules.progress(data(start: "2026-12-16"), now: at("2026-12-16", 23), calendar: cal)
        XCTAssertEqual(p.count, 0)
        XCTAssertEqual(Rules.progress(data(start: "2026-12-16"), now: at("2026-12-17", 0), calendar: cal).count, 1)
    }

    func testAComplaintStartsAgainAtZeroAndSwitchesTheBand() {
        let d = data(complaints: [at("2026-12-08")])
        let p = Rules.progress(d, now: at("2026-12-08", 20), calendar: cal)
        XCTAssertEqual(p.count, 0); XCTAssertEqual(p.wrist, .right); XCTAssertEqual(p.longest, 7); XCTAssertEqual(p.freeDays, 7)
        let next = Rules.progress(d, now: at("2026-12-10"), calendar: cal)
        XCTAssertEqual(next.count, 1, "the day of the complaint is not free; the 9th is")
        XCTAssertEqual(Rules.progress(data(complaints: [at("2026-12-08"), at("2026-12-08", 15)]), now: at("2026-12-10"), calendar: cal).wrist, .left)
    }

    func testComplaintsBeforeTheStartNeitherSwitchTheBandNorCountAsRestarts() {
        let d = data(start: "2026-12-10", wrist: .left, complaints: [at("2026-12-05")])
        XCTAssertEqual(Rules.progress(d, now: at("2026-12-12"), calendar: cal).wrist, .left)
        XCTAssertEqual(Rules.state(of: "2026-12-05", d, now: at("2026-12-12"), calendar: cal), .beforeStart)
    }

    func testCatchesNeverChangeTheCount() {
        let p = Rules.progress(data(catches: [at("2026-12-05"), at("2026-12-10"), at("2026-12-10", 14)]), now: at("2026-12-10", 18), calendar: cal)
        XCTAssertEqual(p.count, 9); XCTAssertEqual(p.caughtToday, 2); XCTAssertEqual(p.wrist, .left)
    }

    func testARemovedComplaintNoLongerCounts() {
        var d = data(complaints: [at("2026-12-08")])
        d.complaints[0].meta.deletedAt = .stamp
        XCTAssertEqual(Rules.progress(d, now: at("2026-12-10"), calendar: cal).count, 9)
    }

    func testStagesFollowTheLongestRun() {
        XCTAssertEqual(Stage.of(longest: 2), .unaware); XCTAssertEqual(Stage.of(longest: 3), .aware)
        XCTAssertEqual(Stage.of(longest: 10), .trying); XCTAssertEqual(Stage.of(longest: 21), .done)
        XCTAssertTrue(Rules.progress(data(start: "2026-11-01"), now: at("2026-12-01"), calendar: cal).everDone)
    }

    func testDayStatesForTheMonth() {
        let d = data(start: "2026-12-03", complaints: [at("2026-12-05"), at("2026-12-10", 9)])
        let now = at("2026-12-10", 18)
        XCTAssertEqual(Rules.state(of: "2026-12-02", d, now: now, calendar: cal), .beforeStart)
        XCTAssertEqual(Rules.state(of: "2026-12-04", d, now: now, calendar: cal), .free)
        XCTAssertEqual(Rules.state(of: "2026-12-05", d, now: now, calendar: cal), .restarted)
        XCTAssertEqual(Rules.state(of: "2026-12-10", d, now: now, calendar: cal), .todayRestarted)
        XCTAssertEqual(Rules.state(of: "2026-12-11", d, now: now, calendar: cal), .future)
    }

    func testMostOftenKind() {
        var d = data()
        d.complaints = [Complaint(at: at("2026-12-02"), kind: "gossip"), Complaint(at: at("2026-12-03"), kind: "criticism"),
                        Complaint(at: at("2026-12-04"), kind: "criticism"), Complaint(at: at("2026-11-04"), kind: "gossip"),
                        Complaint(at: at("2026-11-05"), kind: "gossip")]
        XCTAssertEqual(Rules.mostOften(month: "2026-12", d, calendar: cal)?.kind, .criticism)
        XCTAssertEqual(Rules.mostOften(month: "2026-12", d, calendar: cal)?.times, 2)
        XCTAssertNil(Rules.mostOften(month: "2026-10", d, calendar: cal))
    }

    /// The Lock Screen works the count out alone; it must agree with the app every day for a month.
    func testWidgetCountAgreesWithTheApp() {
        let d = data(start: "2026-12-01", complaints: [at("2026-12-04"), at("2026-12-12", 8)])
        for day in 1...31 {
            let now = at(String(format: "2026-12-%02d", day), 17)
            let p = Rules.progress(d, now: now, calendar: cal)
            var shown = d; shown.complaints = d.complaints.filter { $0.at <= now }
            let snap = WidgetSnapshot(data: shown, progress: Rules.progress(shown, now: now, calendar: cal), calendar: cal)
            XCTAssertEqual(snap.count(at: now, calendar: cal), Rules.progress(shown, now: now, calendar: cal).count, "day \(day)")
            _ = p
        }
    }

    func testTheDemoIsDaySevenOnTheLeftWrist() {
        let p = Rules.progress(.sample(now: at("2026-12-16", 9), calendar: cal), now: at("2026-12-16", 9), calendar: cal)
        XCTAssertEqual(p.count, 7); XCTAssertEqual(p.wrist, .left); XCTAssertEqual(p.longest, 7); XCTAssertEqual(p.caughtToday, 3)
    }
}
