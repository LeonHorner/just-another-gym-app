import ActivityKit
import Foundation

/// Shared ActivityKit payload compiled into both the main app and the Live Activity extension.
struct RestTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var exerciseName: String
        var setLabel: String
        var targetSummary: String
        var endDate: Date
        var totalSeconds: Int
        var isFinished: Bool
    }

    var sessionId: String
}
