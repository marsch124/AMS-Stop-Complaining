import SwiftUI
import WidgetKit
import AppIntents
import StopCore

/// The band's blue (lilac until 0.2.1).
private let band = Color(red: 0.145, green: 0.388, blue: 0.922)
/// Caught it in time: berry, as in the app (green until 0.2.1).
private let caughtGreen = Color(red: 0.761, green: 0.216, blue: 0.478)

@main
struct StopWidgets: WidgetBundle {
    var body: some Widget {
        ComplainedControl()
        CaughtControl()
        DayWidget()
    }
}

/// Lock Screen / Control Center / Action Button: "I complained".
struct ComplainedControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.schabbauer.AMSStopComplaining.complained") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "amsstop://complained")!)) {
                Label("I complained", systemImage: "exclamationmark.bubble.fill")
            }
            .tint(band)
        }
        .displayName("I complained")
        .description("Switches your band to the other wrist and starts again.")
    }
}

/// Lock Screen / Control Center: "Caught it in time".
struct CaughtControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.schabbauer.AMSStopComplaining.caught") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "amsstop://caught")!)) {
                Label("Caught it in time", systemImage: "hand.raised.fill")
            }
            .tint(caughtGreen)
        }
        .displayName("Caught it in time")
        .description("Counts a complaint you stopped in time. Your band stays.")
    }
}

struct DayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    var count: Int { snapshot?.count(at: date) ?? 0 }
    /// The day he is on ("Day 3"), as on Today.
    var day: Int { snapshot?.day(at: date) ?? 0 }
    var longest: Int { snapshot?.longest(at: date) ?? 0 }
}

/// The count works itself out at every 7 pm (the end of a day of the count), so it stays right without the app opening.
struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry {
        DayEntry(date: Date(), snapshot: WidgetSnapshot(started: true, startDay: Day.adding(Day.today, days: -7) ?? Day.today,
                                                        lastComplaintDay: "", longest: 7, wrist: .left))
    }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : DayEntry(date: Date(), snapshot: SnapshotKeychain.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let snap = SnapshotKeychain.read()
        let cal = Calendar.current
        var entries = [DayEntry(date: Date(), snapshot: snap)]
        var d = Date()
        for _ in 0..<7 {
            d = DayClock.nextChange(after: d, calendar: cal)
            entries.append(DayEntry(date: d.addingTimeInterval(1), snapshot: snap))
            d = d.addingTimeInterval(2)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.schabbauer.AMSStopComplaining.day", provider: DayProvider()) { entry in
            DayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
                .widgetURL(Route.today.url)
        }
        .configurationDisplayName("Day of 21")
        .description("The day you are on and where your band is.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

struct DayWidgetView: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let started = entry.snapshot?.started == true
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(min(entry.count, 21)), in: 0...21) {
                Text("of 21")
            } currentValueLabel: {
                Text(started ? "\(min(entry.day, 21))" : "–").font(.title3.bold())
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Stop Complaining").font(.headline).widgetAccentable()
                Text(started ? Rules.dayLine(entry.day) : "Not started").font(.subheadline)
                Text(started ? "Band \(entry.snapshot!.wrist.title) · best \(entry.longest)" : "Open the app to start").font(.caption)
            }
        case .accessoryInline:
            Text(started ? "\(Rules.dayLine(entry.day)) · band \(entry.snapshot!.wrist.rawValue)" : "Stop Complaining")
        default:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: "circle.circle.fill").foregroundStyle(band)
                    Spacer()
                    Text(started ? entry.snapshot!.wrist.rawValue.capitalized : "").font(.caption.weight(.semibold)).foregroundStyle(band)
                }
                Spacer(minLength: 0)
                Text(started ? (entry.day > 21 ? "21 days!" : "Day \(entry.day)") : "Start").font(.system(size: 34, weight: .bold, design: .rounded)).minimumScaleFactor(0.6)
                Text(entry.day > 21 ? "You did it" : "of 21 days").font(.subheadline).foregroundStyle(.secondary)
                ProgressView(value: Double(min(entry.count, 21)), total: 21).tint(band)
                Text("Longest run \(entry.longest)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
