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
        var variantName: String?
        var setLabel: String
        var targetSummary: String
        /// Suggested values, for example "80 kg × 8". Only set when they differ from what checking off would log.
        var suggestionSummary: String?
        var completedSets: Int
        var totalSets: Int
        var canCheckOff: Bool
        var phase: LiveActivityPhase
        var endDate: Date
        var totalSeconds: Int
        /// Language selected in the app, because the extension cannot read the app's settings.
        var languageCode: String?

        /// Exercise name with its variant, for example "Row · Cable".
        var exerciseTitle: String {
            guard let variantName, !variantName.isEmpty else { return exerciseName }
            return "\(exerciseName) · \(variantName)"
        }
    }

    var sessionId: String
}
