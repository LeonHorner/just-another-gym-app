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
