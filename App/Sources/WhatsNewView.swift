import SwiftUI
import StopCore

/// "What's new": every version, newest first. Push it inside an existing NavigationStack.
struct WhatsNewView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.gap) {
                ForEach(ChangeLog.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            IconBadge(symbol: "sparkles", colour: Theme.settings, size: 36)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Version \(entry.version)").font(.headline)
                                Text(entry.date).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        group("New", entry.new, Theme.caught)
                        group("Changed", entry.changed, Theme.history)
                        group("Fixed", entry.fixed, Theme.settings)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .accessibilityIdentifier("whatsnew-\(entry.version)")
                }
            }
            .padding(Theme.edge)
        }
        .background(Theme.page(scheme))
        .accessibilityIdentifier("whatsnew-screen")
        .navigationTitle("What's new")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func group(_ title: String, _ items: [String], _ colour: Color) -> some View {
        if !items.isEmpty {
            PartHeading(text: title, colour: colour).padding(.top, 4)
            ForEach(Array(items.enumerated()), id: \.offset) { _, text in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Circle().fill(Theme.ink(colour, scheme)).frame(width: 5, height: 5).offset(y: -2).accessibilityHidden(true)
                    Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
