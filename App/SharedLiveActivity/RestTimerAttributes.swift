import ActivityKit
import Foundation

/// Phase displayed by the persistent workout Live Activity.
enum LiveActivityPhase: String, Codable, Hashable, Sendable {
    case ready
    case resting
    case restFinished
    case workoutComplete
}

/// Shared ActivityKit payload compiled into both the main app and the Live Activity extension.
struct RestTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var exerciseName: String
        var setLabel: String
        var targetSummary: String
        var completedSets: Int
        var totalSets: Int
        var canCheckOff: Bool
        var phase: LiveActivityPhase
        var endDate: Date
        var totalSeconds: Int
    }

    var sessionId: String
}
