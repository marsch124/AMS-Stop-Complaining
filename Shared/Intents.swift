import AppIntents
import Foundation
import StopCore

// The Action Button, the Lock Screen / Control Center button and Siri. Each opens the app and does its thing
// there (so nothing is ever saved outside the app's own safe saving). Compiled into the app AND the widget.

/// "I complained": the band switches and "Turn it around" opens.
struct ComplainedIntent: AppIntent {
    static let title: LocalizedStringResource = "I complained"
    static let description = IntentDescription("Switches your band to the other wrist and starts again at day 0.")
    static let openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        Router.shared.go(.complained)
        #endif
        return .result()
    }
}

/// "Caught it in time": counts one; the band stays.
struct CaughtIntent: AppIntent {
    static let title: LocalizedStringResource = "Caught it in time"
    static let description = IntentDescription("Counts a complaint you stopped before saying it. Your band stays.")
    static let openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        Router.shared.go(.caught)
        #endif
        return .result()
    }
}

/// The evening check.
struct EveningIntent: AppIntent {
    static let title: LocalizedStringResource = "Evening check"
    static let description = IntentDescription("Opens \"What went well today?\"")
    static let openAppWhenRun: Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        Router.shared.go(.evening)
        #endif
        return .result()
    }
}
