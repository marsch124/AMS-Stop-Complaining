import SwiftUI
import StopCore

/// Today: the ring (day N of 21), the band's wrist, three figures, "I complained" and "Caught it in time",
/// and the evening check.
struct TodayScreen: View {
    var complained: () -> Void
    var caught: () -> Void
    var openEvening: () -> Void
    @EnvironmentObject private var store: Store
    @ObservedObject private var outside = OutsideState.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let p = Rules.progress(store.data)
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.gap) {
                    if let notice = store.storageNotice { NoticeCard(text: notice, alarm: store.fileState == .damaged || store.saveProblem != nil) }
                    if let problem = store.saveProblem { NoticeCard(text: "Not saved to iCloud: \(problem) It is kept on this iPhone and tried again.", alarm: true) }
                    if let problem = outside.problem {
                        NoticeCard(text: problem, alarm: true).onTapGesture { outside.problem = nil }
                    }
                    ring(p)
                    figures(p)
                    if store.data.settings.started {
                        Button(action: complained) { Label("I complained", systemImage: Theme.complaintSymbol) }
                            .buttonStyle(MainButtonStyle(colour: Theme.band))
                            .accessibilityIdentifier("complained-button")
                            .padding(.top, 4)
                        Button(action: caught) { Label("Caught it in time", systemImage: "hand.raised.fill") }
                            .buttonStyle(TintButtonStyle(colour: Theme.caught))
                            .accessibilityIdentifier("caught-button")
                        eveningCard
                        todayList
                    }
                }
                .padding(.horizontal, Theme.edge).padding(.bottom, 16)
            }
            .background(Theme.page(scheme))
            .navigationTitle("Today")
        }
    }

    // MARK: The ring

    private func ring(_ p: Rules.Progress) -> some View {
        Card {
            VStack(spacing: 10) {
                ZStack {
                    DotRing(dots: Rules.dots(p))
                    VStack(spacing: 2) {
                        Text(p.count >= Rules.goal ? "21 days!" : "Day \(p.day)")
                            .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Text(p.count >= Rules.goal ? "You did it — keep going" : "of 21 days").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 34)
                }
                .frame(width: 214, height: 214)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(p.count >= Rules.goal ? "21 days, you did it" : "Day \(p.day) of 21")
                .accessibilityValue("\(min(p.count, Rules.goal)) free days done")
                .accessibilityIdentifier("ring")
                WristMark(wrist: p.wrist)
                // What the dots mean, on the screen itself.
                HStack(spacing: 10) {
                    ForEach(1...3, id: \.self) { w in dotKey(Theme.week(w), "Week \(w)") }
                    dotKey(Theme.history, "Today")
                }
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityIdentifier("ring-key")
                if p.started, p.doneTonight {
                    // The day's own dot, in its week's colour — the same sign as in the ring.
                    HStack(spacing: 5) {
                        Circle().fill(Theme.week(Rules.week(ofRunDay: p.count))).frame(width: 10, height: 10)
                        Text(p.count > Rules.goal ? "Today is done: a free day" : "Day \(p.count) is done: a free day")
                    }
                    .font(.footnote.weight(.semibold))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("done-tonight")
                } else if p.started, p.day == 0 {
                    Text(p.complainedToday > 0 ? "A fresh start: day 1 begins \(nextDayText)." : "Your first day has not begun yet.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(.vertical, 16).padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private func dotKey(_ colour: Color, _ text: String) -> some View {
        HStack(spacing: 4) { Circle().fill(colour).frame(width: 9, height: 9); Text(text) }
    }

    /// When the running day of the count ends: "today at 19:00" or "tomorrow at 19:00".
    private var nextDayText: String {
        let next = DayClock.nextChange()
        return (Calendar.current.isDateInToday(next) ? "today at " : "tomorrow at ") + next.formatted(date: .omitted, time: .shortened)
    }

    private func figures(_ p: Rules.Progress) -> some View {
        HStack(spacing: Theme.gap) {
            figure("Longest run", p.longest, "days", Theme.band, id: "fig-longest")
            figure("Free days", p.freeDays, "days", Theme.history, id: "fig-free")
            figure("Caught", p.caughtToday, "today", Theme.caught, id: "fig-caught")
        }
    }

    private func figure(_ title: String, _ n: Int, _ unit: String, _ colour: Color, id: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(n)").font(.title2.bold()).monospacedDigit()
                    Text(unit == "days" && n == 1 ? "day" : unit).font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Theme.ink(colour, scheme))
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    // MARK: Evening

    private var eveningCard: some View {
        let e = store.data.evening(Day.today)
        return Button(action: openEvening) {
            HStack(spacing: 10) {
                IconBadge(symbol: "moon.stars.fill", colour: Theme.evening, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Evening check").font(.headline).foregroundStyle(.primary)
                    Text(e.map { $0.isEmpty ? "What went well today?" : $0.wentWell } ?? "What went well today?")
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                // The first photo of the day, small; "+2" on it when there are more.
                if let e, let first = e.photos.first {
                    PhotoThumb(file: first, size: 44)
                        .overlay(alignment: .bottomTrailing) {
                            if e.photos.count > 1 {
                                Text("+\(e.photos.count - 1)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                    .padding(.horizontal, 4).padding(.vertical, 1)
                                    .background(.black.opacity(0.6), in: Capsule()).padding(2)
                            }
                        }
                        .accessibilityLabel(e.photos.count == 1 ? "1 photo" : "\(e.photos.count) photos")
                        .accessibilityIdentifier("evening-thumb")
                }
                if e.map({ !$0.isEmpty }) == true {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(Theme.evening).accessibilityLabel("Filled in").accessibilityIdentifier("evening-done")
                } else {
                    Image(systemName: "chevron.right").font(.body.weight(.semibold)).foregroundStyle(Color.secondary)
                }
            }
            .padding(10)
            .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("evening-card")
    }

    /// What happened today, newest first: each complaint (tap to change what it was) and each catch.
    @ViewBuilder private var todayList: some View {
        let today = DayClock.today()
        let cs = Rules.complaints(on: today, store.data).reversed()
        if !cs.isEmpty {
            PartHeading(text: "Today's complaints", colour: Theme.band).padding(.top, 6)
            Card {
                VStack(spacing: 0) {
                    ForEach(Array(cs)) { c in
                        ComplaintRow(complaint: c)
                        if c.id != cs.last?.id { Divider().padding(.leading, 50) }
                    }
                }
            }
        }
    }
}

/// One complaint in a list: kind, time, its better line and photo. A tap opens "Turn it around" to change it.
struct ComplaintRow: View {
    let complaint: Complaint
    @State private var edit = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button { edit = true } label: {
            HStack(spacing: 10) {
                IconBadge(symbol: complaint.knownKind?.symbol ?? Theme.complaintSymbol, colour: complaint.knownKind?.colour ?? Theme.band)
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text(complaint.knownKind?.title ?? "Complaint").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Spacer()
                        Text(complaint.at, style: .time).font(.footnote).foregroundStyle(.secondary)
                    }
                    if !complaint.better.isEmpty {
                        Text(complaint.better).font(.footnote).foregroundStyle(Theme.ink(Theme.band, scheme)).lineLimit(2)
                    }
                }
                if !complaint.photo.isEmpty { PhotoThumb(file: complaint.photo, size: 40) }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $edit) { TurnAroundSheet(complaint: complaint, isNew: false) }
        .accessibilityIdentifier("complaint-\(complaint.id)")
    }
}

/// A plain notice on top of a page. Red only for an alarm.
struct NoticeCard: View {
    let text: String
    var alarm = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: alarm ? "exclamationmark.triangle.fill" : "icloud").foregroundStyle(alarm ? Theme.warn : Theme.settings)
            Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Theme.wash(alarm ? Theme.warn : Theme.settings, scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityIdentifier("notice")
    }
}

/// The ring of Today: one dot per day of the 21, in three groups of seven — the three weeks, each in its colour.
/// A finished free day is full colour, the day that runs now is orange (as in History), days to come are pale.
struct DotRing: View {
    let dots: [Rules.Dot]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let dot = side * 0.082
            let r = (side - dot) / 2
            // 21 steps and three wider gaps: after day 7, after day 14 and at the top between day 21 and day 1.
            let gap = 13.0, step = (360 - 3 * gap) / Double(Rules.goal)
            ForEach(0..<dots.count, id: \.self) { i in
                let angle = (-90 + gap / 2 + step / 2 + Double(i) * step + Double(i / 7) * gap) * Double.pi / 180
                Circle().fill(colour(i))
                    .frame(width: dot, height: dot)
                    .position(x: g.size.width / 2 + r * cos(angle), y: g.size.height / 2 + r * sin(angle))
            }
        }
        .accessibilityHidden(true)
    }

    private func colour(_ i: Int) -> Color {
        let week = Theme.week(i / 7 + 1)
        switch dots[i] {
        case .done: return week
        case .today: return Theme.history
        case .ahead: return week.opacity(scheme == .dark ? 0.32 : 0.22)
        }
    }
}

/// Which wrist the band is on, as a picture only (his ask, 25 Dec 2026; until then a chip "Band on left wrist"):
/// your two hands as you see them in front of you, thumbs inward, and the blue band under one of them.
/// The band slides across when it changes wrist. VoiceOver still reads "Band on left wrist".
struct WristMark: View {
    let wrist: Wrist
    @Namespace private var space

    var body: some View {
        HStack(spacing: 22) { hand(.left); hand(.right) }
            .animation(.spring(duration: 0.5, bounce: 0.3), value: wrist)
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Band on \(wrist.title)")
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("wrist")
    }

    private func hand(_ side: Wrist) -> some View {
        VStack(spacing: 2) {
            // The symbol's thumb points right: that is your left hand seen from its back. Mirrored it is the right
            // one, so both thumbs point inward, the way you see your own two hands held up in front of you.
            Image(systemName: "hand.raised.fingers.spread.fill")
                .font(.system(size: 34))
                .scaleEffect(x: side == .right ? -1 : 1, y: 1)
                .foregroundStyle(side == wrist ? Color.primary.opacity(0.8) : Color.secondary.opacity(0.35))
            ZStack {
                Capsule().fill(Color(.systemFill)).frame(width: 22, height: 6)          // a bare wrist
                if side == wrist {
                    Capsule().fill(Theme.band).frame(width: 34, height: 10)             // the band
                        .matchedGeometryEffect(id: "band", in: space)
                }
            }
            .frame(height: 10)
        }
    }
}
