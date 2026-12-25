import SwiftUI
import StopCore

/// Settings: your challenge, the evening check, quick logging, your other apps, your data, About.
struct SettingsScreen: View {
    @EnvironmentObject private var store: Store
    @ObservedObject private var outside = OutsideState.shared
    @Environment(\.colorScheme) private var scheme
    @AppStorage("sendToParagon") private var sendToParagon = false
    @State private var changeStart = false
    @State private var askStartOver = false
    @State private var copyNote = ""

    var body: some View {
        let s = store.data.settings
        let p = Rules.progress(store.data)
        NavigationStack {
            Form {
                Section("Your challenge") {
                    row("flag.fill", Theme.band, "Started", s.startDay > Day.today && s.startDay == DayClock.today() ? "This evening, 19:00"
                        : Day.date(s.startDay).map { $0.formatted(.dateTime.day().month(.wide).year()) } ?? "Not yet")
                    row("circle.circle.fill", Theme.band, "Band now on", p.wrist == .left ? "Left wrist" : "Right wrist")
                    row("clock.fill", Theme.history, "A day ends at", "19:00 (7 pm)")
                    Button { changeStart = true } label: { label("calendar.badge.clock", Theme.band, "Change start day or wrist") }
                        .accessibilityIdentifier("settings-change-start")
                    Button { askStartOver = true } label: { label("arrow.counterclockwise", Theme.band, "Start over from today") }
                        .accessibilityIdentifier("settings-start-over")
                }
                Section {
                    Toggle(isOn: Binding(get: { s.eveningOn }, set: { on in store.setReminder { $0.eveningOn = on }; if on { Reminders.ask() } })) {
                        label("moon.stars.fill", Theme.evening, "Remind me in the evening")
                    }
                    .tint(Theme.evening)
                    .accessibilityIdentifier("settings-evening")
                    if s.eveningOn {
                        DatePicker(selection: Binding(get: { eveningTime(s) }, set: { t in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: t)
                            store.setReminder { $0.eveningHour = c.hour ?? 21; $0.eveningMinute = c.minute ?? 0 }
                        }), displayedComponents: .hourAndMinute) {
                            label("clock.fill", Theme.evening, "At")
                        }
                    }
                    if outside.remindersDenied {
                        Text("Notifications are off for Stop Complaining. Turn them on in the iPhone's Settings › Notifications.")
                            .font(.footnote).foregroundStyle(Theme.warn)
                    }
                } header: { Text("Evening check") } footer: { Text("One reminder a day: \"What went well today?\" A tap opens the evening check.") }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        label("button.horizontal.top.press.fill", Theme.band, "Action Button")
                        Text("iPhone Settings › Action Button › Controls › \"I complained\". One press switches your band, like the real one.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        label("lock.iphone", Theme.band, "Lock Screen and Control Center")
                        Text("Touch and hold the Lock Screen › Customize › Lock Screen › tap a button at the bottom › \"I complained\". The day count can go there as a widget too.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: { Text("Without opening the app") }

                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        label("figure.walk", Color(hex: "5B4BC4"), "Walk Through")
                        Text(outside.walkLine).font(.footnote).foregroundStyle(outside.walkOK ? Color.secondary : Theme.warn)
                            .accessibilityIdentifier("settings-walk-line")
                    }
                    Toggle(isOn: $sendToParagon) {
                        VStack(alignment: .leading, spacing: 2) {
                            label("book.closed.fill", Color(hex: "E8604C"), "Evening line into PARAGON")
                            Text("On Save in the evening check, PARAGON adds the line to today's daily note.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .tint(Theme.evening)
                    VStack(alignment: .leading, spacing: 2) {
                        label("checklist", Color(hex: "2F8F5B"), "Tracking")
                        Text("A complaint-free day can tick a habit in Tracking once Tracking reads this figure (its next release).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: { Text("Your other apps") } footer: {
                    Text("Walk Through can open this app at amsstop://evening, amsstop://complained or amsstop://today.")
                }

                Section {
                    row("icloud.fill", Theme.settings, "iCloud", store.cloudLine)
                    if let last = store.lastSynced { row("arrow.triangle.2.circlepath", Theme.settings, "Last read", last.formatted(date: .omitted, time: .shortened)) }
                    Button { store.syncNow() } label: { label("arrow.triangle.2.circlepath", Theme.settings, store.syncing ? "Syncing…" : "Sync now") }
                        .disabled(store.syncing)
                    NavigationLink { SafetyCopiesView() } label: {
                        label("lifepreserver.fill", Theme.settings, "Safety copies (\(store.safetyCopies.count))")
                    }
                    .accessibilityIdentifier("settings-copies")
                    row("number", Theme.settings, "Stored", "\(store.data.liveComplaints.count) complaints · \(store.data.liveCatches.count) caught · \(store.data.liveEvenings.count) evenings")
                } header: { Text("Your data") } footer: { Text("Everything is in iCloud Drive (folder AMS Stop Complaining), photos too. A safety copy is made every day; 60 are kept.") }

                Section("About") {
                    NavigationLink { GuideView() } label: { label("questionmark.circle.fill", Theme.history, "How it works") }
                        .accessibilityIdentifier("settings-guide")
                    NavigationLink { WhatsNewView() } label: { label("sparkles", Theme.kind, "What's new") }
                        .accessibilityIdentifier("settings-whatsnew")
                    row("info.circle.fill", Theme.settings, "Version", AppVersion.text)
                        .accessibilityIdentifier("settings-version")
                    Text("After the book A Complaint Free World by Will Bowen.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $changeStart) { ChangeStartSheet() }
            .confirmationDialog("Start over from today?", isPresented: $askStartOver, titleVisibility: .visible) {
                Button("Start over") {
                    // The band stays where it is now; today's complaints count again from the new start, so step back over them.
                    let p = Rules.progress(store.data)
                    store.chooseStart(day: DayClock.today(), wrist: p.complainedToday % 2 == 0 ? p.wrist : p.wrist.other)
                }
            } message: { Text("You start again at day 1; longest run and free days count from now too. Every complaint, catch, evening and photo stays in History.") }
        }
    }

    private func eveningTime(_ s: Settings) -> Date {
        Calendar.current.date(bySettingHour: s.eveningHour, minute: s.eveningMinute, second: 0, of: Date()) ?? Date()
    }

    private func label(_ symbol: String, _ colour: Color, _ title: String) -> some View {
        HStack(spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 28)
            Text(title).foregroundStyle(.primary)
        }
    }

    private func row(_ symbol: String, _ colour: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 28)
            Text(title)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Change the start day and the first wrist. Cancel leaves both as they were.
struct ChangeStartSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var day = Date()
    @State private var wrist: Wrist = .left

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        NavigationStack {
            Form {
                // Up to the day that runs now: after 7 pm that is already tomorrow's date.
                DatePicker("Start day", selection: $day, in: ...(Day.date(DayClock.today()) ?? Date()), displayedComponents: .date)
                Picker("Band started on", selection: $wrist) {
                    Text("Left wrist").tag(Wrist.left)
                    Text("Right wrist").tag(Wrist.right)
                }
                Section { } footer: { Text("Days before the start day are not counted. Complaints stay where they are. A day ends at 19:00; after that the next date is the day that runs.") }
            }
            .navigationTitle("Start")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.chooseStart(day: Day.text(day), wrist: wrist)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("start-save")
                }
            }
            .onAppear {
                day = Day.date(store.data.settings.startDay) ?? Date()
                wrist = store.data.settings.startWrist
            }
        }
    }
}

/// The safety copies: make one now, or put everything back as it was in one (after keeping a copy of now).
struct SafetyCopiesView: View {
    @EnvironmentObject private var store: Store
    @State private var restoreURL: URL?
    @State private var note = ""
    /// What each copy holds, read in the background (a copy may still have to come from iCloud). Missing = not read yet.
    @State private var holds: [URL: CopyInfo] = [:]
    enum CopyInfo { case holds(String), inCloud, unreadable }
    /// Raised to read the rows again (a copy asked of iCloud may have arrived).
    @State private var again = 0

    var body: some View {
        List {
            Section {
                Button { note = store.writeCopy(named: "Copy") ? "A copy was made and checked." : "The copy could not be made." } label: {
                    Label("Make a copy now", systemImage: "plus.circle.fill")
                }
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
            Section("Put back") {
                ForEach(store.safetyCopies, id: \.self) { url in
                    Button { restoreURL = url } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(url.deletingPathExtension().lastPathComponent).foregroundStyle(.primary)
                            switch holds[url] {
                            case .some(.holds(let line)): Text(line).font(.footnote).foregroundStyle(.secondary)
                            case .some(.inCloud): Text("Still coming from iCloud").font(.footnote).foregroundStyle(.secondary)
                            case .some(.unreadable): Text("Cannot be read").font(.footnote).foregroundStyle(Theme.warn)
                            case .none: Text("Reading …").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if store.safetyCopies.isEmpty { Text("None yet — the first is made with your first save of the day.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Safety copies")
        .onAppear { store.refreshCopies() }
        .task(id: "\(store.safetyCopies.count) \(store.safetyCopies.first?.lastPathComponent ?? "") \(again)") {
            // One copy after the other, each shown as soon as it is read; one still in iCloud is asked for, not waited for.
            for u in store.safetyCopies {
                let info = await Task.detached(priority: .userInitiated) { () -> CopyInfo in
                    guard Copies.isOnDevice(u) else { try? FileManager.default.startDownloadingUbiquitousItem(at: u); return .inCloud }
                    guard let raw = try? Data(contentsOf: u), let d = try? JSONDecoder.app.decode(StopData.self, from: raw) else { return .unreadable }
                    return .holds("\(d.liveComplaints.count) complaints · \(d.liveCatches.count) caught · \(d.liveEvenings.count) evenings")
                }.value
                if Task.isCancelled { return }
                holds[u] = info
            }
        }
        .confirmationDialog("Put everything back as it was in this copy?", isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible) {
            Button("Put back") {
                guard let u = restoreURL else { return }
                if !Copies.isOnDevice(u) {
                    // Asked of iCloud again, and the rows are read again in a moment.
                    try? FileManager.default.startDownloadingUbiquitousItem(at: u)
                    holds[u] = .inCloud; note = "This copy is still coming from iCloud. Try again in a moment."
                    Task { try? await Task.sleep(nanoseconds: 3_000_000_000); again += 1 }
                    return
                }
                note = store.restore(from: u) ? "Put back. A copy of before was kept." : "It could not be put back."
            }
        } message: { Text("A copy of how it is now is kept first, so this can be undone.") }
    }
}
