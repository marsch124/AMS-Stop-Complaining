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
    @State private var whatCounts = false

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
                        VStack(spacing: 4) {
                            Button(action: complained) { Label("I complained", systemImage: "arrow.left.arrow.right") }
                                .buttonStyle(MainButtonStyle(colour: Theme.band))
                                .accessibilityIdentifier("complained-button")
                            Text("Switches your band and starts again at day 0").font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.top, 4)
                        Button(action: caught) { Label("Caught it in time", systemImage: "hand.raised.fill") }
                            .buttonStyle(TintButtonStyle(colour: Theme.caught))
                            .accessibilityIdentifier("caught-button")
                        Button { whatCounts = true } label: { Label("What counts as a complaint?", systemImage: "quote.bubble") }
                            .font(.subheadline.weight(.semibold)).tint(Theme.band)
                            .accessibilityIdentifier("what-counts")
                        eveningCard
                        todayList
                    }
                }
                .padding(.horizontal, Theme.edge).padding(.bottom, 16)
            }
            .background(Theme.page(scheme))
            .navigationTitle("Today")
            .sheet(isPresented: $whatCounts) { WhatCountsView(next: .complain(complained)) }
        }
    }

    // MARK: The ring

    private func ring(_ p: Rules.Progress) -> some View {
        Card {
            VStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Theme.wash(Theme.band, scheme), lineWidth: 18)
                    Circle().trim(from: 0, to: max(0.001, p.ring))
                        .stroke(Theme.band, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text(p.count >= Rules.goal ? "21 days!" : "Day \(p.count)")
                            .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Text(p.count >= Rules.goal ? "You did it — keep going" : "of 21 days").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 22)
                }
                .frame(width: 190, height: 190)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Day \(p.count) of 21")
                .accessibilityIdentifier("ring")
                Label("Band on \(p.wrist.title)", systemImage: "circle.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink(Theme.band, scheme))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Theme.wash(Theme.band, scheme), in: Capsule())
                    .accessibilityIdentifier("wrist")
                if p.count == 0 && p.started {
                    Text(p.complainedToday > 0 ? "A fresh start: tomorrow is day 1 if today stays clean from here." : "Today counts as day 1 once it is over.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(.vertical, 16).padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
        }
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
                IconBadge(symbol: "moon.stars.fill", colour: Theme.evening)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Evening check").font(.headline).foregroundStyle(.primary)
                    Text(e.map { $0.isEmpty ? "What went well today?" : $0.wentWell } ?? "What went well today?")
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if let e, !e.photos.isEmpty {
                    Label("\(e.photos.count)", systemImage: "photo.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink(Theme.photos, scheme))
                }
                Image(systemName: e.map { !$0.isEmpty } == true ? "checkmark.circle.fill" : "chevron.right")
                    .font(.body.weight(.semibold)).foregroundStyle(e.map { !$0.isEmpty } == true ? Theme.evening : Color.secondary)
            }
            .padding(10)
            .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("evening-card")
    }

    /// What happened today, newest first: each complaint (tap to change what it was) and each catch.
    @ViewBuilder private var todayList: some View {
        let today = Day.today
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
                IconBadge(symbol: complaint.knownKind?.symbol ?? "arrow.left.arrow.right", colour: complaint.knownKind?.colour ?? Theme.band)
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
