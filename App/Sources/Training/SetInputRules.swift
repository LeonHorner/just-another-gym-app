import GymCore

/// A value that is missing before a set can be logged.
enum SetInputProblem: Equatable {
    case missingWeight
    case missingReps
}

/// Rules of the set input that do not depend on the view.
enum SetInputRules {
    static let deleteKey = "⌫"

    /// The first missing value, or nil when the set is complete. A weight of 0 is allowed.
    static func problem(weight: Double?, reps: Int?, kind: WeightKind) -> SetInputProblem? {
        if kind != .bodyweight && weight == nil { return .missingWeight }
        if (reps ?? 0) <= 0 { return .missingReps }
        return nil
    }

    /// Repetitions offered as quick picks, in ascending order. Working sets get their target range,
    /// a wide one in even steps that end with its maximum. The range does not apply to warm-up sets.
    static func quickReps(for type: SetType, in range: RepRange) -> [Int] {
        guard type == .working else { return [6, 8, 10, 12, 15] }
        let span = range.max - range.min
        let step = max(1, (span + maxQuickReps - 2) / (maxQuickReps - 1))
        return Array(stride(from: range.min, to: range.max, by: step)) + [range.max]
    }

    private static let maxQuickReps = 8

    /// Text after a tap on a keypad key. `replaces` starts a new number instead of extending the shown one.
    static func text(
        after key: String,
        in text: String,
        replaces: Bool,
        maxDigits: Int,
        decimalSeparator: String
    ) -> String {
        if key == deleteKey { return String(text.dropLast()) }
        let current = replaces || text == "0" ? "" : text
        if key == decimalSeparator {
            if current.contains(".") || current.contains(",") { return current }
            return (current.isEmpty ? "0" : current) + key
        }
        let digits = current.prefix { $0 != "." && $0 != "," }.count
        let decimals = current.count - digits - 1
        let isFull = decimals >= 0 ? decimals >= 2 : digits >= maxDigits
        return isFull ? current : current + key
    }
}
