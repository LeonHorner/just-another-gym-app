import ActivityKit
import AppIntents
import Foundation

/// Shared keys stored in `UserDefaults` so Lock Screen intent actions can be noted cleanly.
enum RestTimerCommandKeys {
    static let lastCommandType = "restTimer.lastCommand.type"
    static let lastCommandSeconds = "restTimer.lastCommand.seconds"
    static let lastCommandTimestamp = "restTimer.lastCommand.timestamp"
}

/// Interactive Lock Screen / Dynamic Island intent to extend the rest timer by `+15 s` or `+30 s`.
struct ExtendRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Extend Rest Timer"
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
        let now = Date()
        for activity in Activity<RestTimerAttributes>.activities {
            var state = activity.content.state
            let baseDate = state.isFinished || state.endDate < now ? now : state.endDate
            let newEnd = baseDate.addingTimeInterval(TimeInterval(delta))
            state.endDate = newEnd
            state.totalSeconds = max(state.totalSeconds + delta, Int(newEnd.timeIntervalSince(now)))
            state.isFinished = false
            await activity.update(ActivityContent(state: state, staleDate: newEnd.addingTimeInterval(60)))
        }
        UserDefaults.standard.set("extend", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(delta, forKey: RestTimerCommandKeys.lastCommandSeconds)
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: RestTimerCommandKeys.lastCommandTimestamp)
        return .result()
    }
}

/// Interactive Lock Screen / Dynamic Island intent to dismiss/skip the rest timer.
struct SkipRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Rest Timer"
    static let description = IntentDescription("Dismisses the active rest timer.")

    init() {}

    func perform() async throws -> some IntentResult {
        for activity in Activity<RestTimerAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        UserDefaults.standard.set("skip", forKey: RestTimerCommandKeys.lastCommandType)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: RestTimerCommandKeys.lastCommandTimestamp)
        return .result()
    }
}
