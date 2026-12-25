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

    /// The Lock Screen works the count and the day out alone; they must agree with the app every day for a month,
    /// before and after 7 pm, also with a complaint said after 7 pm (it belongs to the next day).
    func testWidgetCountAgreesWithTheApp() {
        let d = data(start: "2026-12-01", complaints: [at("2026-12-04"), at("2026-12-12", 8), at("2026-12-27", 21)])
        for day in 1...31 {
            for hour in [17, 20] {
                let now = at(String(format: "2026-12-%02d", day), hour)
                var shown = d; shown.complaints = d.complaints.filter { $0.at <= now }
                let p = Rules.progress(shown, now: now, calendar: cal)
                let snap = WidgetSnapshot(data: shown, progress: p, calendar: cal)
                XCTAssertEqual(snap.count(at: now, calendar: cal), p.count, "day \(day) \(hour):00")
                XCTAssertEqual(snap.day(at: now, calendar: cal), p.day, "day \(day) \(hour):00")
            }
        }
    }

    /// His report, 25 Dec 2026: free days on 23 and 24 Dec, History showed a third day, Today said "Day 2".
    /// The day you are on is the count + 1; the ring has two full dots and today's.
    func testTheDayIsTheDayYouAreOn() {
        let d = data(start: "2026-12-17", complaints: [at("2026-12-19"), at("2026-12-20"), at("2026-12-22")])
        let p = Rules.progress(d, now: at("2026-12-25", 16), calendar: cal)
        XCTAssertEqual(p.count, 2); XCTAssertEqual(p.day, 3); XCTAssertEqual(p.longest, 2); XCTAssertEqual(p.freeDays, 5)
        let dots = Rules.dots(p)
        XCTAssertEqual(dots.count, 21); XCTAssertEqual(Array(dots.prefix(4)), [.done, .done, .today, .ahead])
        // A complaint today: day 0, no dot is today's.
        var c = d; c.complaints.append(Complaint(at: at("2026-12-25", 15)))
        let q = Rules.progress(c, now: at("2026-12-25", 16), calendar: cal)
        XCTAssertEqual(q.day, 0); XCTAssertFalse(Rules.dots(q).contains(.today)); XCTAssertFalse(Rules.dots(q).contains(.done))
        // The first day is day 1; before the start day nothing runs.
        XCTAssertEqual(Rules.progress(data(start: "2026-12-26"), now: at("2026-12-26", 9), calendar: cal).day, 1)
        XCTAssertEqual(Rules.progress(data(start: "2026-12-28"), now: at("2026-12-26", 9), calendar: cal).day, 0)
        XCTAssertEqual([1, 7, 8, 14, 15, 21, 30].map(Rules.week(ofRunDay:)), [1, 1, 2, 2, 3, 3, 3])
    }

    /// Since 25 Dec 2026 a day of the count ends at 7 pm: a clean day is a free day from then on, and what is
    /// said after 7 pm belongs to the next day. Nothing before that date moves.
    func testADayEndsAtSevenPm() {
        let d = data(start: "2026-12-17", complaints: [at("2026-12-19"), at("2026-12-20", 21), at("2026-12-22")])
        XCTAssertEqual(Rules.state(of: "2026-12-20", d, now: at("2026-12-25", 16), calendar: cal), .restarted, "an old evening complaint stays on its date")
        XCTAssertEqual(DayClock.day(of: at("2026-12-25", 18), calendar: cal), "2026-12-25")
        XCTAssertEqual(DayClock.day(of: at("2026-12-25", 19), calendar: cal), "2026-12-26")
        XCTAssertEqual(DayClock.nextChange(after: at("2026-12-25", 16), calendar: cal), at("2026-12-25", 19))
        XCTAssertEqual(DayClock.nextChange(after: at("2026-12-25", 19), calendar: cal), at("2026-12-26", 19))
        // 19:30 on the 25th: the 25th is a free day, day 4 runs; the other apps still get 2 until midnight.
        let evening = at("2026-12-25", 19).addingTimeInterval(1800)
        let p = Rules.progress(d, now: evening, calendar: cal)
        XCTAssertEqual(p.count, 3); XCTAssertEqual(p.day, 4); XCTAssertEqual(p.freeDays, 6); XCTAssertTrue(p.doneTonight)
        XCTAssertEqual(p.eveningDay, 3, "the evening check at 19:30 is about the 25th, day 3"); XCTAssertEqual(p.countByDate, 2)
        XCTAssertEqual(Rules.state(of: "2026-12-25", d, now: evening, calendar: cal), .free)
        XCTAssertEqual(Rules.state(of: "2026-12-26", d, now: evening, calendar: cal), .today)
        XCTAssertEqual(Rules.DayIndex(d, now: evening, calendar: cal).runDay["2026-12-25"], 3)
        // A complaint at 21:00: it counts for the 26th; the 25th stays free.
        var c = d; c.complaints.append(Complaint(at: at("2026-12-25", 21)))
        let late = at("2026-12-25", 22)
        let q = Rules.progress(c, now: late, calendar: cal)
        XCTAssertEqual(q.count, 0); XCTAssertEqual(q.day, 0); XCTAssertEqual(q.complainedToday, 1); XCTAssertFalse(q.doneTonight)
        XCTAssertEqual(q.freeDays, 6); XCTAssertEqual(q.countByDate, 2)
        XCTAssertEqual(q.eveningDay, 3, "the 25th was day 3, also after a complaint at 21:00")
        // A complaint at 15:00, the evening check at 20:00: the date's day is 0, not the new day 1.
        var afternoon = d; afternoon.complaints.append(Complaint(at: at("2026-12-25", 15)))
        let r = Rules.progress(afternoon, now: at("2026-12-25", 20), calendar: cal)
        XCTAssertEqual(r.day, 1); XCTAssertEqual(r.eveningDay, 0); XCTAssertFalse(r.doneTonight); XCTAssertEqual(r.countByDate, 0)
        // A start this evening (start day = the 26th, which begins at 19:00 on the 25th): the 25th lies before day 1.
        var fresh = d; fresh.settings.startDay = "2026-12-26"
        let f = Rules.progress(fresh, now: at("2026-12-25", 20), calendar: cal)
        XCTAssertEqual(f.day, 1); XCTAssertEqual(f.eveningDay, -1, "the date before the start day is not day 0")
        XCTAssertEqual(Rules.dayLine(3), "Day 3 of 21"); XCTAssertEqual(Rules.dayLine(21), "Day 21 of 21"); XCTAssertEqual(Rules.dayLine(22), "21 days done"); XCTAssertEqual(Rules.dayLine(-1), "Before day 1")
        XCTAssertEqual(Rules.state(of: "2026-12-25", c, now: late, calendar: cal), .free)
        XCTAssertEqual(Rules.state(of: "2026-12-26", c, now: late, calendar: cal), .todayRestarted)
        XCTAssertEqual(Rules.complaints(on: "2026-12-26", c, calendar: cal).count, 1)
        // The 26th started again; at 7 pm on the 26th day 1 begins.
        XCTAssertEqual(Rules.progress(c, now: at("2026-12-26", 12), calendar: cal).countByDate, 0)
        XCTAssertEqual(Rules.progress(c, now: at("2026-12-26", 20), calendar: cal).day, 1)
    }

    func testTheDemoIsDaySevenOnTheLeftWrist() {
        let p = Rules.progress(.sample(now: at("2026-12-16", 9), calendar: cal), now: at("2026-12-16", 9), calendar: cal)
        XCTAssertEqual(p.count, 7); XCTAssertEqual(p.wrist, .left); XCTAssertEqual(p.longest, 7); XCTAssertEqual(p.caughtToday, 3)
    }
}
