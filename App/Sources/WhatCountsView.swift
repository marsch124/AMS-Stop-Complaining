import SwiftUI
import StopCore

/// "What counts?": the book's meaning in plain words, a three-question check, and his own rules.
/// `afterCheck` offers the step that fits where it was opened: on Today "I complained", in Turn it around "Take it back".
struct WhatCountsView: View {
    enum Next { case none, complain(() -> Void), takeBack(() -> Void) }
    var next: Next = .none
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var answers: [Bool] = []
    @State private var editing: OwnRule?

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    meaning
                    PartHeading(text: "Does it count?", colour: Theme.band).padding(.top, 4)
                    check
                    PartHeading(text: "My own rules", colour: Theme.band).padding(.top, 4)
                    ownRules
                }
                .padding(Theme.edge)
            }
            .background(Theme.page(scheme))
            .navigationTitle("What counts?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold).tint(Theme.band).accessibilityIdentifier("counts-done")
                }
            }
            .sheet(item: $editing) { OwnRuleSheet(rule: $0) }
        }
    }

    // MARK: The meaning

    private var meaning: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    IconBadge(symbol: "quote.bubble.fill", colour: Theme.band, size: 32)
                    Text(WhatCounts.meaning).font(.headline).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                ForEach(WhatCounts.lines.indices, id: \.self) { i in
                    let l = WhatCounts.lines[i]
                    line(l.symbol, l.text, l.counts)
                }
                Text("After Will Bowen, A Complaint Free World.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .accessibilityIdentifier("counts-meaning")
    }

    private func line(_ symbol: String, _ text: String, _ counts: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.body).frame(width: 24)
                .foregroundStyle(counts ? Theme.band : Color.secondary)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: The check — one question at a time

    private var check: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(WhatCounts.questions.indices, id: \.self) { i in
                        Capsule().fill(i < answers.count ? (answers[i] ? Theme.band : Color.secondary) : Color(.systemFill)).frame(height: 5)
                    }
                }
                if let verdict = WhatCounts.verdict(answers) {
                    verdictView(verdict)
                } else {
                    Text("Question \(answers.count + 1) of \(WhatCounts.questions.count)").font(.caption).foregroundStyle(.secondary)
                    Text(WhatCounts.questions[answers.count]).font(.headline).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("counts-question")
                    HStack(spacing: Theme.gap) {
                        Button { withAnimation { answers.append(true) } } label: { Label("Yes", systemImage: "checkmark") }
                            .buttonStyle(TintButtonStyle(colour: Theme.band)).accessibilityIdentifier("counts-yes")
                        Button { withAnimation { answers.append(false) } } label: { Label("No", systemImage: "xmark") }
                            .buttonStyle(TintButtonStyle(colour: .gray)).accessibilityIdentifier("counts-no")
                    }
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder private func verdictView(_ counts: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: counts ? "arrow.left.arrow.right" : "equal", colour: counts ? Theme.band : .gray, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(counts ? "It counts." : "It does not count.").font(.headline)
                Text(counts ? "Switch your band — and say it again, better." : "Your band stays where it is.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("counts-verdict")
        switch (counts, next) {
        case (true, .complain(let go)):
            // Turn it around opens once this page has closed (two sheets at the same moment: the second is dropped).
            Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { go() } } label: { Label("I complained", systemImage: "arrow.left.arrow.right") }
                .buttonStyle(MainButtonStyle(colour: Theme.band))
        case (false, .takeBack(let go)):
            Button { dismiss(); go() } label: { Label("Take it back", systemImage: "arrow.uturn.backward") }
                .buttonStyle(MainButtonStyle(colour: Theme.band))
        default: EmptyView()
        }
        Button { withAnimation { answers = [] } } label: { Label("Check another", systemImage: "arrow.counterclockwise") }
            .font(.subheadline).tint(Theme.band)
    }

    // MARK: His own rules

    private var ownRules: some View {
        VStack(alignment: .leading, spacing: 8) {
            let rules = store.data.liveOwnRules
            if !rules.isEmpty {
                Card {
                    VStack(spacing: 0) {
                        ForEach(rules) { r in
                            Button { editing = r } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(r.text).font(.subheadline).foregroundStyle(.primary).multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(r.counts ? "Counts" : "Doesn't count").font(.caption.weight(.semibold))
                                        .foregroundStyle(r.counts ? Theme.ink(Theme.band, scheme) : .secondary)
                                        .padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(r.counts ? Theme.wash(Theme.band, scheme) : Color(.systemFill), in: Capsule())
                                }
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("own-rule")
                            if r.id != rules.last?.id { Divider().padding(.leading, 12) }
                        }
                    }
                }
                Text("Tap a rule to change or remove it.").font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Add what counts — or doesn't — for you. For example: \"Moaning about the weather counts.\"")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button { editing = OwnRule() } label: { Label("Add my own rule", systemImage: "plus") }
                .buttonStyle(TintButtonStyle(colour: Theme.band))
                .accessibilityIdentifier("own-rule-add")
        }
    }
}

/// Add or change one of his own rules: the words, and whether it counts. Cancel / Save.
struct OwnRuleSheet: View {
    let rule: OwnRule
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var counts = true
    @State private var askRemove = false

    private var isNew: Bool { !store.data.ownRules.contains { $0.id == rule.id } }

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("For example: Moaning about the weather", text: $text, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("own-rule-text")
                    Picker("This", selection: $counts) {
                        Text("Counts").tag(true)
                        Text("Doesn't count").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("own-rule-counts")
                } footer: { Text("Counts: switch your band when it happens. Doesn't count: the band stays.") }
                if !isNew {
                    Section {
                        Button("Remove this rule", role: .destructive) { askRemove = true }
                    }
                }
            }
            .navigationTitle(isNew ? "My own rule" : "Change rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // Start from the rule as it is NOW (another device may have changed or removed it meanwhile).
                        let current = store.data.ownRules.first { $0.id == rule.id }
                        if current?.isRemoved == true { dismiss(); return }
                        var r = current ?? rule
                        r.text = text.trimmingCharacters(in: .whitespacesAndNewlines); r.counts = counts
                        store.save(r, in: \.ownRules)
                        dismiss()
                    }
                    .fontWeight(.semibold).tint(Theme.band)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("own-rule-save")
                }
            }
            .confirmationDialog("Remove this rule?", isPresented: $askRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { store.remove(rule.id, in: \.ownRules); dismiss() }
            }
            .onAppear { text = rule.text; counts = rule.counts }
        }
        .interactiveDismissDisabled(text != rule.text || counts != rule.counts)
    }
}
