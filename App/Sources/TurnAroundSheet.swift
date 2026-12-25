import SwiftUI
import StopCore

/// Right after "I complained" (and from any complaint in a list): what kind it was, the same thing said better,
/// and a photo of what set it off. All optional. Cancel on a NEW complaint takes it back (a mis-tap);
/// Save with nothing filled in is fine.
struct TurnAroundSheet: View {
    let complaint: Complaint
    var isNew = true
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var kind = ""
    @State private var better = ""
    @State private var photo = ""
    @State private var photoProblem: String?
    @State private var askRemove = false
    @State private var loaded = false
    /// Photos taken off or added here: removed from the folder when they end up unused (Save or Cancel).
    @State private var touched: [String] = []
    @State private var whatCounts = false

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        let p = Rules.progress(store.data)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if isNew { banner(p) }
                    PartHeading(text: "What was it?", colour: Theme.band)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.gap), GridItem(.flexible(), spacing: Theme.gap)], spacing: Theme.gap) {
                        ForEach(Kind.allCases) { k in kindButton(k) }
                    }
                    if let k = Kind(rawValue: kind) {
                        Text(k.meaning).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button { whatCounts = true } label: { Label("Not sure it counts? Check it", systemImage: "quote.bubble") }
                        .font(.subheadline).tint(Theme.band)
                        .accessibilityIdentifier("turn-what-counts")
                    PartHeading(text: "Say it again, better", colour: Theme.band).padding(.top, 4)
                    HStack(spacing: Theme.gap) {
                        starter("I get to …", "I get to ")
                        starter("Could we …", "Could we ")
                    }
                    TextField("For example: I get to finish the report tonight.", text: $better, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(10)
                        .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                        .accessibilityIdentifier("better-field")
                    Text("\"I have to\" becomes \"I get to\". Or turn it into a request someone can say yes to.")
                        .font(.footnote).foregroundStyle(.secondary)
                    PartHeading(text: "A photo of what set it off", colour: Theme.photos).padding(.top, 4)
                    if photo.isEmpty {
                        AddPhotoButtons(limit: 1) { add($0) }
                    } else {
                        HStack(spacing: 10) {
                            PhotoThumb(file: photo, size: 84)
                            Button(role: .destructive) { touched.append(photo); photo = "" } label: { Label("Remove photo", systemImage: "minus.circle") }
                                .accessibilityIdentifier("photo-remove")
                            Spacer()
                        }
                    }
                    if let photoProblem { NoticeCard(text: photoProblem, alarm: true) }
                    Text(isNew ? "Everything here is optional. Cancel means it was a mis-tap: your band goes back."
                               : "Everything here is optional.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top, 2)
                    if !isNew {
                        Button(role: .destructive) { askRemove = true } label: { Label("Remove this complaint", systemImage: "trash") }
                            .frame(maxWidth: .infinity).padding(.top, 6)
                            .accessibilityIdentifier("complaint-remove")
                    }
                }
                .padding(Theme.edge)
            }
            .background(Theme.page(scheme))
            .sheet(isPresented: $whatCounts) { WhatCountsView(next: isNew ? .takeBack(cancel) : .none) }
            .navigationTitle("Turn it around")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }.accessibilityIdentifier("turn-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.fontWeight(.semibold).tint(Theme.band).accessibilityIdentifier("turn-save")
                }
            }
            .confirmationDialog("Remove this complaint?", isPresented: $askRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { store.remove(complaint.id, in: \.complaints); PhotoFiles.discard(touched + [photo], store.data); dismiss() }
            } message: { Text("Your count and your band's wrist are worked out again without it.") }
        }
        .interactiveDismissDisabled()
        .accessibilityIdentifier("turn-sheet")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let live = store.data.complaints.first { $0.id == complaint.id } ?? complaint
            kind = live.kind; better = live.better; photo = live.photo
        }
    }

    private func banner(_ p: Rules.Progress) -> some View {
        Card {
            HStack(spacing: 10) {
                IconBadge(symbol: Theme.complaintSymbol, colour: Theme.band, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Band now on \(p.wrist.title)").font(.headline)
                    Text("Day \(p.day) · your longest run stays \(days(p.longest))").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
        }
        .accessibilityIdentifier("turn-banner")
    }

    private func kindButton(_ k: Kind) -> some View {
        let on = kind == k.rawValue
        return Button { kind = on ? "" : k.rawValue } label: {
            HStack(spacing: 8) {
                Image(systemName: k.symbol).font(.body.weight(.semibold)).frame(width: 22)
                Text(k.title).font(.subheadline.weight(on ? .semibold : .regular))
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.footnote.weight(.bold)) }
            }
            .foregroundStyle(on ? Theme.ink(Theme.band, scheme) : .primary)
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Theme.band : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("kind-\(k.rawValue)")
    }

    private func starter(_ title: String, _ text: String) -> some View {
        Button {
            let t = better.trimmingCharacters(in: .whitespaces)
            better = t.isEmpty ? text : text + t.prefix(1).lowercased() + t.dropFirst()
        } label: { Text(title).font(.subheadline.weight(.semibold)) }
        .buttonStyle(.bordered).tint(Theme.band)
    }

    private func add(_ image: UIImage) {
        switch PhotoFiles.save(image) {
        case .success(let name): photo = name; touched.append(name); photoProblem = nil
        case .failure(let e): photoProblem = e.text
        }
    }

    private func cancel() {
        if isNew { store.remove(complaint.id, in: \.complaints) }
        // Photos added here and never saved go; the saved one stays (unless this new complaint was taken back).
        let saved = store.data.complaints.first { $0.id == complaint.id && !$0.isRemoved }?.photo ?? ""
        PhotoFiles.discard((touched + [photo]).filter { $0 != saved }, store.data)
        dismiss()
    }

    private func save() {
        var c = store.data.complaints.first { $0.id == complaint.id } ?? complaint
        c.kind = kind; c.better = better.trimmingCharacters(in: .whitespacesAndNewlines); c.photo = photo
        if Store.isDemo && complaint.id == "c_picture" { dismiss(); return }
        store.save(c, in: \.complaints)
        PhotoFiles.discard(touched, store.data)
        dismiss()
    }
}
