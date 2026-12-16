import SwiftUI
import StopCore

// The look: Apple's own grouped pages and cards, tight spacing, Apple's text sizes, a large icon on every row.
// Each part has its own colour. Purple = your band (and the main button). Green = caught it in time.
// Red is kept for alarms only (a save that did not go through). No teal.

extension Color {
    /// "AF52DE" → colour.
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Theme {
    /// The band: the ring, "I complained", the wrist, a started-again day.
    /// The purple of the approved picture (iOS 26's own purple is much pinker): AF52DE by day, BF5AF2 at night.
    static let band = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.749, green: 0.353, blue: 0.949, alpha: 1)
                                                                     : UIColor(red: 0.686, green: 0.322, blue: 0.871, alpha: 1) })
    /// Caught it in time — the only green in the app.
    static let caught = Color(.systemGreen)
    /// Free days total, History (amber).
    static let history = Color(hex: "D9821F")
    /// What you say most often (brown).
    static let kind = Color(.systemBrown)
    /// The evening check: a night colour. (Pink was too close to the alarm red.)
    static let evening = Color(.systemIndigo)
    static let photos = Color(.systemBlue)
    static let settings = Color(hex: "2F6FB7")
    /// Alarms only: a save that did not go through, a damaged file.
    static let warn = Color(.systemRed)

    static let edge: CGFloat = 16
    static let gap: CGFloat = 8
    static let corner: CGFloat = 14

    static func page(_ scheme: ColorScheme) -> Color { Color(.systemGroupedBackground) }
    static func card(_ scheme: ColorScheme) -> Color { Color(.secondarySystemGroupedBackground) }
    /// A card washed in a colour: a light tint by day, a deeper one at night.
    static func wash(_ c: Color, _ scheme: ColorScheme) -> Color { c.opacity(scheme == .dark ? 0.24 : 0.13) }
    /// Words in a colour on the page: brighter at night so they stay readable.
    static func ink(_ c: Color, _ scheme: ColorScheme) -> Color { scheme == .dark ? c.mix(with: .white, by: 0.25) : c }
}

/// A large symbol in a full-colour rounded square — the start of every row.
struct IconBadge: View {
    var symbol: String
    var colour: Color
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(colour, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The main button: always full colour, full width.
struct MainButtonStyle: ButtonStyle {
    var colour: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(colour.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

/// A tinted button: the colour's wash with its words in the colour.
struct TintButtonStyle: ButtonStyle {
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.ink(colour, scheme))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.wash(colour, scheme).opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

/// A small heading in the part's colour.
struct PartHeading: View {
    var text: String
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(text).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink(colour, scheme))
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// A white (night: dark grey) card.
struct Card<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card(scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

extension Kind {
    /// Every kind is a complaint: all in the band's purple (one colour, one meaning).
    var colour: Color { Theme.band }
}

/// "1 day" / "12 days".
func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }

/// The version shown in the app (from the build settings).
enum AppVersion {
    static var text: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }
}
