import SwiftUI
import StopCore

// The look: Apple's own grouped pages and cards, tight spacing, Apple's text sizes, a large icon on every row.
// Each part has its own colour. Since 0.3 (his pick "2c", 25 Dec 2026: "I don't like the lilac … this should not be
// the signature colour of the app anymore"): blue = your band and the main button; each week of the 21 days has its
// own colour (week 1 blue, week 2 green, week 3 gold); orange = today; berry = caught it in time.
// Red is kept for alarms only (a save that did not go through). No teal. No lilac.

extension Color {
    /// "AF52DE" → colour.
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Theme {
    private static func pair(_ day: String, _ night: String) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: night)) : UIColor(Color(hex: day)) })
    }
    /// The band: "I complained", the wrist, a started-again day. Blue (lilac AF52DE until 0.2.1). Also week 1.
    static let band = pair("2563EB", "5B8DEF")
    /// The hand whose wrist has the band, on Today (0.3.1): a light skin colour. Means only that.
    static let skin = pair("E3AE8A", "E8B896")
    /// The three weeks of the 21 days: the dots of the ring and a free day in History. Week 1 is the band's blue.
    static let week2 = pair("2E9E5B", "3DBB74")
    static let week3 = pair("E5A800", "F2BC1B")
    static func week(_ n: Int) -> Color { n <= 1 ? band : n == 2 ? week2 : week3 }
    /// Words and numbers on a week's disc: white, but dark on gold (white on gold cannot be read).
    static func onWeek(_ n: Int) -> Color { n >= 3 ? Color.black.opacity(0.85) : .white }
    /// Words in a week's colour on the page: gold is darkened by day so it stays readable.
    static func weekInk(_ n: Int, _ scheme: ColorScheme) -> Color { n >= 3 && scheme != .dark ? Color(hex: "9A6F00") : ink(week(n), scheme) }
    /// Caught it in time — berry (green until 0.2.1; green is week 2 now).
    static let caught = pair("C2377A", "E05A99")
    /// "What counts": its tab and its headings — brown, like "what you say most often" (green is week 2 only).
    static let counts = kind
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

    /// A complaint said out loud — on "I complained", on every complaint row and photo. (Two arrows until 0.2.1.)
    static let complaintSymbol = "exclamationmark.bubble.fill"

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
    /// Every kind is a complaint: all in the band's blue (one colour, one meaning).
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
