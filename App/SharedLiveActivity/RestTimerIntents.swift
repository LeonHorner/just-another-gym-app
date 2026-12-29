import ActivityKit
import AppIntents
import Foundation

/// Shared keys stored in `UserDefaults` so Lock Screen intent actions can be noted cleanly.
enum RestTimerCommandKeys {
    static let lastCommandType = "restTimer.lastCommand.type"
    static let lastCommandSeconds = "restTimer.lastCommand.seconds"
    static let lastCommandTimestamp = "restTimer.lastCommand.timestamp"
}

/// Main-actor hook bridging `LiveActivityIntent` actions directly into the live app session.
@MainActor
enum LiveActivityActionBridge {
    static var onExtendRest: ((Int) -> Void)?
    static var onSkipRest: (() -> Void)?
    static var onCheckOffCurrentSet: (() -> Void)?
    static var onUseSuggestion: (() -> Void)?
}

// The intents of the Live Activity are `alwaysAllowed`, so that the app itself never asks to unlock the device: they only
// touch the running workout. iOS can still ask, depending on its own settings.

/// Interactive Lock Screen / Dynamic Island intent to extend the rest timer by `+15 s` or `+30 s`.
struct ExtendRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Extend Rest Timer"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let description = IntentDescription("Adds extra seconds to the active rest timer.")

    @Parameter(title: "Seconds")
    var seconds: Int

    init() {
        self.seconds = 15
    }

    init(seconds: Int) {
        self.seconds = seconds
    }

    func perform() async throws -> some IntentResult {
        let delta = max(5, seconds)
        let handled = await MainActor.run {
            if let handler = LiveActivityActionBridge.onExtendRest {
                handler(delta)
                return true
            }
            return false
        }
        let now = Date()
        if !handled {
            for activity in Activity<RestTimerAttributes>.activities {
                var state = activity.content.state
                let baseDate = state.phase != .resting || state.endDate < now ? now : state.endDate
                let newEnd = baseDate.addingTimeInterval(TimeInterval(delta))
                state.endDate = newEnd
                state.totalSeconds = max(
                    state.totalSeconds + delta,
                    Int(ceil(newEnd.timeIntervalSince(now)))
                )
                state.phase = .resting
                await activity.update(ActivityContent(state: state, staleDate: state.staleDate))
            }
        }
        UserDefaults.standard.set("extend", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(delta, forKey: RestTimerCommandKeys.lastCommandSeconds)
        UserDefaults.standard.set(
            now.timeIntervalSince1970,
            forKey: RestTimerCommandKeys.lastCommandTimestamp
        )
        return .result()
    }
}

/// Interactive Lock Screen / Dynamic Island intent to skip the rest timer while keeping the workout Live Activity visible.
struct SkipRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Rest Timer"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let description = IntentDescription(
        "Skips the current rest period while keeping the workout Live Activity active."
    )

    init() {}

    func perform() async throws -> some IntentResult {
        let handled = await MainActor.run {
            if let handler = LiveActivityActionBridge.onSkipRest {
                handler()
                return true
            }
            return false
        }
        if !handled {
            for activity in Activity<RestTimerAttributes>.activities {
                var state = activity.content.state
                state.phase = .ready
                await activity.update(ActivityContent(state: state, staleDate: state.staleDate))
            }
        }
        UserDefaults.standard.set("skip", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(
            Date().timeIntervalSince1970,
            forKey: RestTimerCommandKeys.lastCommandTimestamp
        )
        return .result()
    }
}

/// Interactive Lock Screen / Dynamic Island intent to check off the current set using its suggested or selected values.
struct CheckOffCurrentSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Check Off Set"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let description = IntentDescription(
        "Logs the current set with its suggested or selected weight and reps."
    )

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            LiveActivityActionBridge.onCheckOffCurrentSet?()
        }
        UserDefaults.standard.set("checkOff", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(
            Date().timeIntervalSince1970,
            forKey: RestTimerCommandKeys.lastCommandTimestamp
        )
        return .result()
    }
}

/// Interactive Lock Screen / Dynamic Island intent to log the current set with the suggested instead of the entered values.
struct UseSuggestionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Use suggestion"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let description = IntentDescription(
        "Logs the current set with its suggested weight and reps."
    )

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            LiveActivityActionBridge.onUseSuggestion?()
        }
        UserDefaults.standard.set("useSuggestion", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(
            Date().timeIntervalSince1970,
            forKey: RestTimerCommandKeys.lastCommandTimestamp
        )
        return .result()
    }
}
