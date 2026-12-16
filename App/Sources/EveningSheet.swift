import SwiftUI
import StopCore

/// The evening check of one day: what went well, up to four photos, and (optional) the line into PARAGON's
/// daily note. Cancel leaves everything as it was.
struct EveningSheet: View {
    let day: String
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @State private var wentWell = ""
    @State private var photos: [String] = []
    @State private var touched: [String] = []
    @State private var problem: String?
    @State private var loaded = false
    @AppStorage("sendToParagon") private var sendToParagon = false

    var body: some View { sheetBody.countsAsSheet() }

    @ViewBuilder private var sheetBody: some View {
        let p = Rules.progress(store.data)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Card {
                        HStack(spacing: 10) {
                            IconBadge(symbol: "moon.stars.fill", colour: Theme.evening, size: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(day == Day.today ? "Day \(p.count) of 21" : dayTitle(day)).font(.headline)
                                Text("Caught today: \(Rules.catches(on: day, store.data).count) · complaints: \(Rules.complaints(on: day, store.data).count)")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                    }
                    PartHeading(text: "What went well today?", colour: Theme.evening)
                    TextField("For example: asked for help instead of grumbling.", text: $wentWell, axis: .vertical)
                        .lineLimit(3...8)
                        .padding(10)
                        .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                        .accessibilityIdentifier("evening-field")
                    PartHeading(text: "Photos of the day (\(photos.count) of \(Evening.maxPhotos))", colour: Theme.photos).padding(.top, 4)
                    if !photos.isEmpty {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gap), count: 4), spacing: Theme.gap) {
                            ForEach(photos, id: \.self) { f in
                                PhotoThumb(file: f, size: 80)
                                    .overlay(alignment: .topTrailing) {
                                        Button { photos.removeAll { $0 == f }; touched.append(f) } label: {
                                            Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.6))
                                        }
                                        .padding(3)
                                        .accessibilityLabel("Remove this photo")
                                    }
                            }
                        }
                    }
                    if photos.count < Evening.maxPhotos {
                        AddPhotoButtons(limit: Evening.maxPhotos - photos.count) { add($0) }
                    }
                    if let problem { NoticeCard(text: problem, alarm: true) }
                    if day == Day.today {
                        Toggle(isOn: $sendToParagon) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Also write it in PARAGON").font(.subheadline.weight(.semibold))
                                Text("On Save, PARAGON opens and adds the line to today's daily note.").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .tint(Theme.evening)
                        .padding(10)
                        .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                        .accessibilityIdentifier("paragon-toggle")
                    }
                }
                .padding(Theme.edge)
            }
            .background(Theme.page(scheme))
            .navigationTitle("Evening check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { cancel() }.accessibilityIdentifier("evening-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(p) }.fontWeight(.semibold).tint(Theme.evening).accessibilityIdentifier("evening-save")
                }
            }
        }
        .interactiveDismissDisabled()
        .accessibilityIdentifier("evening-sheet")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let e = store.data.evening(day) { wentWell = e.wentWell; photos = e.photos }
        }
    }

    private func add(_ image: UIImage) {
        guard photos.count < Evening.maxPhotos else { return }
        switch PhotoFiles.save(image) {
        case .success(let name): photos.append(name); touched.append(name); problem = nil
        case .failure(let e): problem = e.text
        }
    }

    private func cancel() {
        let saved = store.data.evening(day)?.photos ?? []
        PhotoFiles.discard(touched.filter { !saved.contains($0) }, store.data)
        dismiss()
    }

    private func save(_ p: Rules.Progress) {
        var e = store.data.evening(day) ?? Evening(day: day)
        let text = wentWell.trimmingCharacters(in: .whitespacesAndNewlines)
        e.wentWell = text; e.photos = photos
        if !Store.isDemo { store.save(e, in: \.evenings) }
        PhotoFiles.discard(touched, store.data)
        dismiss()
        if sendToParagon, day == Day.today, !text.isEmpty, let url = ParagonLink.url(wentWell: text, progress: p) {
            openURL(url) { ok in if !ok { Outside.problem = "PARAGON did not open, so the line is only here. Is PARAGON on this iPhone?" } }
        }
    }
}
