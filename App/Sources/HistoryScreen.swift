import SwiftUI
import StopCore

/// History: a month of days (disc in its week's colour = free, blue ring = started again, berry dot = caught it, orange
/// disc = today), the year in short,
/// and every photo. A tap on a day shows everything of that day.
struct HistoryScreen: View {
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var view = HistoryScreen.firstView
    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Day.date(DayClock.today()) ?? Date()))!
    @State private var openDay: DayPick?
    @State private var openPhoto: Rules.PhotoItem?

    /// `-history year|photos` opens on that view (pictures).
    private static let firstView: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-history"), i + 1 < a.count else { return "month" }
        return a[i + 1]
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    Picker("Show", selection: $view) {
                        Text("Month").tag("month")
                        Text("Year").tag("year")
                        Text("Photos").tag("photos")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("history-view")
                    .padding(.bottom, 4)
                    switch view {
                    case "year": YearView(pick: { month = $0; view = "month" })
                    case "photos": photoGrid
                    default: monthView
                    }
                }
                .padding(.horizontal, Theme.edge).padding(.bottom, 16)
            }
            .background(Theme.page(scheme))
            .navigationTitle("History")
            .sheet(item: $openDay) { DayDetail(day: $0.id) }
            .sheet(item: $openPhoto) { PhotoViewer(item: $0) }
        }
    }

    // MARK: Month

    private var monthKey: String { String(Day.text(month).prefix(7)) }

    @ViewBuilder private var monthView: some View {
        Card {
            VStack(spacing: 8) {
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                    Spacer()
                    Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 30) }
                        .accessibilityLabel("Month before").accessibilityIdentifier("month-back")
                    Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 30) }
                        .accessibilityLabel("Next month").accessibilityIdentifier("month-next")
                }
                .tint(Theme.ink(Theme.band, scheme))
                MonthGrid(month: month, open: { openDay = DayPick(id: $0) })
                VStack(spacing: 4) {
                    HStack(spacing: 10) {
                        legend(AnyView(Circle().fill(Theme.history)), "Today")
                        Text("Free day:")
                        ForEach(1...3, id: \.self) { w in legend(AnyView(Circle().fill(Theme.week(w))), "week \(w)") }
                    }
                    HStack(spacing: 10) {
                        legend(AnyView(Circle().strokeBorder(Theme.band, lineWidth: 2)), "Started again")
                        legend(AnyView(Circle().fill(Theme.caught).frame(width: 6, height: 6)), "Caught it")
                    }
                }
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityIdentifier("month-legend")
                Text("Tap a day to see it.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
        }
        let caught = store.data.liveCatches.filter { DayClock.day(of: $0.at).hasPrefix(monthKey) }.count
        let started = store.data.settings.startDay
        let restarts = Set(store.data.liveComplaints.map { DayClock.day(of: $0.at) }.filter { $0.hasPrefix(monthKey) && $0 >= started }).count
        Card {
            VStack(spacing: 0) {
                row("Most often", Rules.mostOften(month: monthKey, store.data).map { "\($0.kind.title) · \($0.times)" } ?? "Nothing marked", Theme.kind)
                Divider().padding(.leading, 12)
                row("Caught in time", "\(caught)", Theme.caught)
                Divider().padding(.leading, 12)
                row("Days started again", "\(restarts)", Theme.band)
            }
        }
        .accessibilityIdentifier("month-figures")
        journey
    }

    private func legend(_ mark: AnyView, _ text: String) -> some View {
        HStack(spacing: 4) { mark.frame(width: 10, height: 10); Text(text) }
    }

    private func row(_ title: String, _ value: String, _ colour: Color) -> some View {
        HStack {
            Text(title).font(.body)
            Spacer()
            Text(value).font(.body.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme))
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var journey: some View {
        let p = Rules.progress(store.data)
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Your journey").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("Stage \(p.stage.rawValue) of 4").font(.footnote).foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    ForEach(Stage.allCases, id: \.rawValue) { s in
                        Capsule().fill(s.rawValue <= p.stage.rawValue ? Theme.band : Color(.systemFill)).frame(height: 6)
                    }
                }
                HStack {
                    ForEach(Stage.allCases, id: \.rawValue) { s in
                        Text(s.title).font(.caption.weight(s == p.stage ? .bold : .regular))
                            .foregroundStyle(s == p.stage ? Theme.ink(Theme.band, scheme) : .secondary)
                            .frame(maxWidth: .infinity, alignment: s == .unaware ? .leading : s == .done ? .trailing : .center)
                    }
                }
                Text(p.stage.meaning).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("journey")
    }

    private func shift(_ n: Int) {
        if let m = Calendar.current.date(byAdding: .month, value: n, to: month) { month = m }
    }

    // MARK: Photos

    @ViewBuilder private var photoGrid: some View {
        let items = Rules.photos(store.data)
        if items.isEmpty {
            Card {
                VStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled").font(.largeTitle).foregroundStyle(Theme.photos)
                    Text("No photos yet").font(.headline)
                    Text("Add one in the evening check, or to a complaint: what set it off.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(20).frame(maxWidth: .infinity)
            }
        } else {
            let byDay = Dictionary(grouping: items, by: \.day)
            ForEach(byDay.keys.sorted(by: >), id: \.self) { day in
                PartHeading(text: dayTitle(day), colour: Theme.photos).padding(.top, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(byDay[day] ?? []) { item in
                        Button { openPhoto = item } label: {
                            GeometryReader { g in PhotoThumb(file: item.file, size: g.size.width) }
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(alignment: .bottomLeading) {
                                    if item.fromComplaint {
                                        Image(systemName: Theme.complaintSymbol).font(.caption2.weight(.bold)).foregroundStyle(.white)
                                            .padding(4).background(Theme.band, in: Circle()).padding(4)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("photo-\(item.file)")
                    }
                }
            }
            Text("A blue speech bubble on a photo: it belongs to a complaint.").font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
        }
    }
}

struct DayPick: Identifiable { let id: String }

/// The days of one month, Monday first. Free days a disc in the colour of their week, started-again days a blue ring,
/// a berry dot under a day with a catch. Today has a disc of its own — History's orange (his pick, 25 Dec 2026; black/white looked sad) — and is never
/// drawn as a free day (it is not over yet); when today started again, the blue ring sits around that disc.
struct MonthGrid: View {
    let month: Date
    var open: (String) -> Void
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        var cal = Calendar.current; cal.firstWeekday = 2
        let first = month
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let index = Rules.DayIndex(store.data)
        let caughtDays = Set(index.catchDays.keys)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
            // Three kinds of cell in one grid: each needs ids of its own, or SwiftUI drops the days 1–6 (seen 16 Dec).
            ForEach(Array(0..<7).map { "head\($0)" }, id: \.self) { key in
                Text(["M", "T", "W", "T", "F", "S", "S"][Int(key.dropFirst(4))!]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(Array(0..<lead).map { "lead\($0)" }, id: \.self) { _ in Color.clear.frame(height: 34) }
            ForEach(Array(1...count).map { "day\($0)" }, id: \.self) { dayID in
                let n = Int(dayID.dropFirst(3))!
                let date = cal.date(byAdding: .day, value: n - 1, to: first)!
                let key = Day.text(date)
                dayCell(n, state: Rules.state(of: key, in: index), caught: caughtDays.contains(key), week: Rules.week(ofRunDay: index.runDay[key] ?? 1))
                    .onTapGesture { if key <= DayClock.today() { open(key) } }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("day-\(key)")
            }
        }
    }

    /// `week`: for a free day, the week of its run (1, 2, 3) — its disc has that week's colour, as on Today's ring.
    @ViewBuilder private func dayCell(_ n: Int, state: Rules.DayState, caught: Bool, week: Int) -> some View {
        let mark = Rules.mark(state)
        ZStack {
            switch mark.disc {
            case .free: Circle().fill(Theme.week(week))
            case .today: Circle().fill(Theme.history)
            case .none: EmptyView()
            }
            // Around today's disc, with a gap; on any other day the ring is the day's own outline.
            if mark.ring { Circle().strokeBorder(Theme.band, lineWidth: 2).padding(mark.disc == .today ? -4 : 0) }
            Text("\(n)").font(.subheadline.weight(mark.disc != .none || mark.ring ? .semibold : .regular)).monospacedDigit()
                .foregroundStyle(mark.disc == .free ? Theme.onWeek(week) : mark.disc != .none ? Color.white
                                 : mark.ring ? Theme.ink(Theme.band, scheme) : state == .future ? Color.secondary.opacity(0.6) : Color.secondary)
        }
        .frame(width: 32, height: 32)
        .overlay(alignment: .bottom) {
            // Under today's outer ring when there is one, so the two marks never touch.
            if caught { Circle().fill(Theme.caught).frame(width: 6, height: 6).offset(y: mark.ring && mark.disc == .today ? 11 : 6) }
        }
        .frame(height: 38)
        .accessibilityLabel("\(n), " + label(state) + (caught ? ", caught it" : ""))
    }

    private func label(_ s: Rules.DayState) -> String {
        switch s {
        case .free: "free day"
        case .restarted: "started again"
        case .today: "today"
        case .todayRestarted: "today, started again"
        case .future: "not yet"
        case .beforeStart: "before the start"
        }
    }
}

/// The year at a glance: one row per month with its free days, restarts and catches. A tap opens that month.
struct YearView: View {
    var pick: (Date) -> Void
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var year = Calendar.current.component(.year, from: Day.date(DayClock.today()) ?? Date())

    var body: some View {
        let cal = Calendar.current
        let index = Rules.DayIndex(store.data)
        let rows = (1...12).compactMap { m -> (Date, Int, Int, Int)? in
            guard let start = cal.date(from: DateComponents(year: year, month: m, day: 1)) else { return nil }
            let key = String(format: "%04d-%02d", year, m)
            let n = cal.range(of: .day, in: .month, for: start)?.count ?? 30
            var free = 0, restart = 0
            for d in 0..<n {
                let k = Day.text(cal.date(byAdding: .day, value: d, to: start)!)
                switch Rules.state(of: k, in: index) { case .free: free += 1; case .restarted, .todayRestarted: restart += 1; default: break }
            }
            let caught = index.catchDays.filter { $0.key.hasPrefix(key) }.values.reduce(0, +)
            return (start, free, restart, caught)
        }
        Card {
            VStack(spacing: 0) {
                HStack {
                    Text(String(year)).font(.headline)
                    Spacer()
                    Button { year -= 1 } label: { Image(systemName: "chevron.left").frame(width: 36, height: 30) }.accessibilityLabel("Year before")
                    Button { year += 1 } label: { Image(systemName: "chevron.right").frame(width: 36, height: 30) }.accessibilityLabel("Next year")
                }
                .tint(Theme.ink(Theme.band, scheme))
                .padding(.horizontal, 12).padding(.vertical, 8)
                ForEach(rows, id: \.0) { r in
                    Divider().padding(.leading, 12)
                    Button { pick(r.0) } label: {
                        HStack(spacing: 8) {
                            Text(r.0.formatted(.dateTime.month(.abbreviated))).font(.body).frame(width: 44, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(Color(.systemFill))
                                    .overlay(alignment: .leading) { Capsule().fill(Theme.history).frame(width: g.size.width * CGFloat(r.1) / 31) }
                            }
                            .frame(height: 8)
                            Text("\(r.1)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.ink(Theme.history, scheme)).frame(width: 24, alignment: .trailing)
                            Label { Text("\(r.2)") } icon: { Image(systemName: "circle").fontWeight(.bold).foregroundStyle(Theme.ink(Theme.band, scheme)) }.font(.footnote).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                            Label("\(r.3)", systemImage: "hand.raised.fill").font(.footnote).foregroundStyle(Theme.ink(Theme.caught, scheme)).frame(width: 46, alignment: .trailing)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(r.0.formatted(.dateTime.month(.wide))): \(r.1) free days, started again \(r.2) times, caught \(r.3)")
                }
            }
        }
        .accessibilityIdentifier("year-view")
        Text("Orange bar = free days in the month. Ring = days started again. Hand = caught in time. Tap a month to open it.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

/// Everything of one day: its state, complaints (tap to change), catches, and the evening check with its photos.
struct DayDetail: View {
    let day: String
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var editEvening = false
    @State private var openPhoto: Rules.PhotoItem?

    var body: some View { sheetBody.countsAsSheet() }

    /// A finished free day in its week's colour; the day that runs now orange (today); any other day grey.
    private var freeColour: Color {
        if let n = Rules.DayIndex(store.data).runDay[day] { return Theme.week(Rules.week(ofRunDay: n)) }
        return day == DayClock.today() ? Theme.history : Color.gray
    }

    @ViewBuilder private var sheetBody: some View {
        let cs = Rules.complaints(on: day, store.data)
        let caught = Rules.catches(on: day, store.data).count
        let e = store.data.evening(day)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    Card {
                        HStack(spacing: 10) {
                            IconBadge(symbol: cs.isEmpty ? "checkmark.circle.fill" : Theme.complaintSymbol,
                                      colour: !cs.isEmpty ? Theme.band : freeColour, size: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(stateText(Rules.state(of: day, store.data))).font(.headline)
                                Text("Caught in time: \(caught)").font(.footnote).foregroundStyle(Theme.ink(Theme.caught, scheme))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                    }
                    if !cs.isEmpty {
                        PartHeading(text: "Complaints", colour: Theme.band).padding(.top, 4)
                        Card {
                            VStack(spacing: 0) {
                                ForEach(cs) { c in
                                    ComplaintRow(complaint: c)
                                    if c.id != cs.last?.id { Divider().padding(.leading, 50) }
                                }
                            }
                        }
                    }
                    PartHeading(text: "Evening check", colour: Theme.evening).padding(.top, 4)
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(e.map { $0.wentWell.isEmpty ? "Nothing written." : $0.wentWell } ?? "Not filled in.")
                                .font(.body).foregroundStyle(e?.wentWell.isEmpty == false ? .primary : .secondary)
                            if let e, !e.photos.isEmpty {
                                HStack(spacing: 6) {
                                    ForEach(e.photos, id: \.self) { f in
                                        Button { openPhoto = Rules.PhotoItem(file: f, day: day, fromComplaint: false, caption: e.wentWell) } label: { PhotoThumb(file: f, size: 72) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                            // After 7 pm the next date's day already runs, but its evening check belongs to that date.
                            if day <= Day.today {
                                Button { editEvening = true } label: { Label(e == nil ? "Fill in" : "Change", systemImage: "pencil") }
                                    .buttonStyle(TintButtonStyle(colour: Theme.evening))
                                    .accessibilityIdentifier("day-evening-edit")
                            } else {
                                Text("This day began at 7 pm. Its evening check opens on \(dayTitle(day)).").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                    }
                }
                .padding(Theme.edge)
            }
            .background(Theme.page(scheme))
            .navigationTitle(dayTitle(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("day-done") } }
            .sheet(isPresented: $editEvening) { EveningSheet(day: day) }
            .sheet(item: $openPhoto) { PhotoViewer(item: $0) }
        }
        .accessibilityIdentifier("day-detail")
    }

    private func stateText(_ s: Rules.DayState) -> String {
        switch s {
        case .free: "A free day"
        case .restarted: "Started again"
        case .today: "Today — so far free"
        case .todayRestarted: "Today — started again"
        case .future: "Not yet"
        case .beforeStart: "Before your start"
        }
    }
}
