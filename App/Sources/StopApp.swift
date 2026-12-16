import SwiftUI
import StopCore
import UserNotifications

@main
struct StopApp: App {
    @StateObject private var store = Store()
    @StateObject private var router = Router.shared

    init() {
        UNUserNotificationCenter.current().delegate = ReminderTaps.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store).environmentObject(router)
                .modifier(TestLook())
        }
    }
}

/// `-look dark` / `-look light` force the look for pictures (simulators turn dark by themselves after sunset).
private struct TestLook: ViewModifier {
    private static let forced: ColorScheme? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-look"), i + 1 < a.count else { return nil }
        return a[i + 1] == "dark" ? .dark : a[i + 1] == "light" ? .light : nil
    }()
    func body(content: Content) -> some View { content.preferredColorScheme(TestLook.forced) }
}

/// Where a link, the Lock Screen button, the Action Button or a reminder wants to go. Handled once the data is ready.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var pending: Route?
    func go(_ r: Route) { pending = r }
}

/// Three tabs: Today, History, Settings.
struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: Router
    @Environment(\.scenePhase) private var phase
    @State private var tab = RootView.firstTab
    @State private var turnAround: Complaint?
    @State private var evening = false
    @State private var toast: String?

    /// `-tab history|settings` opens on that tab (pictures and screen tests).
    private static let firstTab: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-tab"), i + 1 < a.count else { return "today" }
        return a[i + 1]
    }()

    var body: some View {
        Group {
            if !store.data.settings.started && store.fileState == .ready && !store.needsUpdate {
                FirstStartView()
            } else {
                tabs
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Theme.caught, in: Capsule())
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityIdentifier("toast")
            }
        }
        .sheet(item: $turnAround) { c in TurnAroundSheet(complaint: c) }
        .sheet(isPresented: $evening) { EveningSheet(day: Day.today) }
        .onChange(of: router.pending) { _, _ in handlePending() }
        .onChange(of: store.fileState) { _, _ in handlePending() }
        .onAppear { handlePending(); demoSheet() }
        .onOpenURL { url in if let r = Route(url: url) { router.go(r) } }
        .onChange(of: phase) { _, new in if new == .active { store.load(); Outside.refresh(store) } }
        // Every change (also one arriving from another device) renews the Lock Screen, Walk Through's figure and the reminder.
        .onChange(of: store.data) { _, _ in Outside.refresh(store) }
        .task { Outside.refresh(store) }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max.fill", value: "today") {
                TodayScreen(complained: complained, caught: caught, openEvening: { evening = true })
            }
            Tab("History", systemImage: "calendar", value: "history") { HistoryScreen() }
            Tab("Settings", systemImage: "gearshape.fill", value: "settings") { SettingsScreen() }
        }
        .tint(tab == "history" ? Theme.history : tab == "settings" ? Theme.settings : Theme.band)
    }

    /// "I complained": the band switches at once; the sheet only adds what it was (Cancel takes it back).
    private func complained() {
        let c = Complaint()
        store.save(c, in: \.complaints)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        turnAround = c
    }

    private func caught() {
        store.save(Catch(), in: \.catches)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let n = Rules.progress(store.data).caughtToday
        show("Caught it — \(n) today")
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); withAnimation { if toast == text { toast = nil } } }
    }

    /// Acts on a waiting link once the data is ready (never on a file still being looked for).
    private func handlePending() {
        guard let r = router.pending, store.fileState == .ready, store.data.settings.started else { return }
        router.pending = nil
        turnAround = nil; evening = false
        switch r {
        case .today: tab = "today"
        case .history: tab = "history"
        case .complained: tab = "today"; complained()
        case .caught: tab = "today"; caught()
        case .evening: tab = "today"; evening = true
        }
    }

    /// Pictures: `-sheet turn|evening` opens that sheet on the demo.
    private func demoSheet() {
        let a = ProcessInfo.processInfo.arguments
        guard Store.isDemo, let i = a.firstIndex(of: "-sheet"), i + 1 < a.count else { return }
        if a[i + 1] == "evening" { evening = true }
        if a[i + 1] == "turn" {
            var c = Complaint(kind: Kind.complaint.rawValue, better: "finish the report tonight, so tomorrow is free.")
            c.id = "c_picture"
            turnAround = c
        }
    }
}

/// The very first start: which wrist the band goes on, then Start.
struct FirstStartView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var wrist: Wrist = .left

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "circle.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.band)
                    .frame(maxWidth: .infinity).padding(.top, 30)
                Text("21 days without complaining").font(.title.bold()).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        rule("circle.circle.fill", Theme.band, "Wear a band on one wrist — or picture one here.")
                        rule("arrow.left.arrow.right", Theme.band, "Each time you complain out loud, switch it to the other wrist. The count starts again.")
                        rule("hand.raised.fill", Theme.caught, "Stopped yourself in time? That counts as a win and never resets.")
                        rule("calendar", Theme.history, "21 complaint-free days in a row, and complaining is no longer a habit.")
                    }
                    .padding(12)
                }
                PartHeading(text: "Your band starts on", colour: Theme.band)
                Picker("Your band starts on", selection: $wrist) {
                    Text("Left wrist").tag(Wrist.left)
                    Text("Right wrist").tag(Wrist.right)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("start-wrist")
                Button {
                    store.setSettings { $0.startDay = Day.today; $0.startWrist = wrist }
                    Reminders.ask()
                } label: { Label("Start today", systemImage: "play.fill") }
                .buttonStyle(MainButtonStyle(colour: Theme.band))
                .accessibilityIdentifier("start-button")
                Text("Only what you say out loud counts — thoughts don't. From the book A Complaint Free World by Will Bowen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(Theme.edge)
        }
        .background(Theme.page(scheme))
    }

    private func rule(_ symbol: String, _ colour: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 28)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}
