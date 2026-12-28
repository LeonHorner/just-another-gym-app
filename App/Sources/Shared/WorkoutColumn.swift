import Foundation

/// Optional column next to weight and repetitions in a running workout.
enum WorkoutColumn: String, CaseIterable, Identifiable, Sendable {
    case none
    case rir
    /// Estimated 10RM of each set with the comparison to the previous session.
    case tenRM

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .none: return String(appLocalized: "Off")
        case .rir: return String(appLocalized: "RIR")
        case .tenRM: return String(appLocalized: "10RM")
        }
    }

    var localizedExplanation: String {
        switch self {
        case .none:
            return String(appLocalized: "The workout shows only weight and reps.")
        case .rir:
            return String(appLocalized: "You enter how many more reps would have been possible.")
        case .tenRM:
            return String(
                appLocalized:
                    "Estimated weight you can lift ten times, compared with the same set of last time. You can still enter RIR with the reps."
            )
        }
    }
}
