import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Set input")
struct SetInputRulesTests {
    private func type(_ keys: String, into text: String, replaces: Bool, maxDigits: Int = 4)
        -> String
    {
        var text = text
        for (index, key) in keys.enumerated() {
            text = SetInputRules.text(
                after: String(key),
                in: text,
                replaces: replaces && index == 0,
                maxDigits: maxDigits,
                decimalSeparator: ","
            )
        }
        return text
    }

    @Test("typing replaces the prefilled value")
    func typingReplaces() {
        #expect(type("82,5", into: "80", replaces: true) == "82,5")
        #expect(type(",5", into: "80", replaces: true) == "0,5")
    }

    @Test("typing extends a value that is being entered")
    func typingExtends() {
        #expect(type("5", into: "8", replaces: false) == "85")
        #expect(type("5", into: "0", replaces: false) == "5")
        #expect(type(",,5", into: "8", replaces: false) == "8,5")
    }

    @Test("delete removes the last digit")
    func deleteRemovesLastDigit() {
        #expect(type("⌫", into: "82,5", replaces: true) == "82,")
        #expect(type("⌫", into: "", replaces: false) == "")
    }

    @Test("digits beyond the limit are ignored")
    func limitsDigits() {
        #expect(type("12345", into: "", replaces: false) == "1234")
        #expect(type("1234,567", into: "", replaces: false) == "1234,56")
        #expect(type("1234", into: "", replaces: false, maxDigits: 3) == "123")
    }

    @Test(
        "a set needs a weight unless it is bodyweight, and at least one repetition",
        arguments: [
            (nil, 10, WeightKind.absolute, SetInputProblem.missingWeight),
            (0, 10, .absolute, nil),
            (nil, 10, .bodyweight, nil),
            (50, nil, .absolute, .missingReps),
            (50, 0, .absolute, .missingReps),
            (50, 1, .absolute, nil),
        ] as [(Double?, Int?, WeightKind, SetInputProblem?)]
    )
    func problem(weight: Double?, reps: Int?, kind: WeightKind, expected: SetInputProblem?) {
        #expect(SetInputRules.problem(weight: weight, reps: reps, kind: kind) == expected)
    }
}
