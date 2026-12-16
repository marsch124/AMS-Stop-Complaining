import Foundation

// Invented data for pictures and demo mode (launch argument `-demo`). Nothing real, ever.

public extension StopData {
    /// 16 days in: complaints on the 2nd and 8th day, catches here and there, a few evenings with photos.
    /// Today is day 7 of 21, the band is on the left wrist, the longest run is 7 days (this one).
    /// `photos` names photo files the app has written for the demo (evening photos first, then one complaint photo).
    static func sample(now: Date = Date(), photos: [String] = [], calendar: Calendar = .current) -> StopData {
        let today = calendar.startOfDay(for: now)
        func day(_ back: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(byAdding: .minute, value: hour * 60 + minute, to: calendar.date(byAdding: .day, value: -back, to: today)!)!
        }
        let t = Date.stamp
        var photoQueue = photos
        func photo() -> String { photoQueue.isEmpty ? "" : photoQueue.removeFirst() }
        var d = StopData()
        d.settings = Settings(startDay: Day.text(day(15, 0), calendar: calendar), startWrist: .right, eveningOn: true,
                              eveningHour: 21, eveningMinute: 0, modifiedAt: t)
        let e1 = Evening(day: Day.text(day(1, 0), calendar: calendar), wentWell: "Walked to the harbour with a friend instead of moaning about the rain.",
                         photos: [photo(), photo()].filter { !$0.isEmpty }, now: t)
        let e2 = Evening(day: Day.text(day(3, 0), calendar: calendar), wentWell: "Asked for help with the report instead of grumbling.",
                         photos: [photo()].filter { !$0.isEmpty }, now: t)
        let e3 = Evening(day: Day.text(day(5, 0), calendar: calendar), wentWell: "Caught myself twice in the queue.", now: t)
        d.complaints = [
            Complaint(id: "c_demo1", at: day(14, 9, 15), kind: Kind.complaint.rawValue, better: "I get to start early tomorrow.", now: t),
            Complaint(id: "c_demo2", at: day(14, 17, 40), kind: Kind.criticism.rawValue, now: t),
            Complaint(id: "c_demo3", at: day(8, 12, 5), kind: Kind.criticism.rawValue,
                      better: "Could we agree on one place for the keys?", photo: photo(), now: t),
        ]
        d.catches = [(13, 10), (12, 14), (10, 8), (9, 19), (6, 11), (4, 16), (2, 9), (0, 8), (0, 11), (0, 13)].enumerated().map { i, x in
            Catch(id: "k_demo\(i)", at: day(x.0, x.1), now: t)
        }
        d.evenings = [e1, e2, e3]
        d.ownRules = [OwnRule(text: "Moaning about the weather counts.", counts: true, now: now.addingTimeInterval(-86400 * 14)),
                      OwnRule(text: "Saying a train is late, to plan around it, does not count.", counts: false, now: now.addingTimeInterval(-86400 * 13))]
        return d
    }
}
