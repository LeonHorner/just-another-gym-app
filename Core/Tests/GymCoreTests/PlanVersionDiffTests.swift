import Foundation
import Testing

@testable import GymCore

/// Exercises are named by letters: "a3 b3/1" is a with 3 sets, then b with 3 sets in superset 1.
@Suite("Plan version diff")
struct PlanVersionDiffTests {
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func id(_ name: Character) -> UUID {
        UUID(
            uuidString: "00000000-0000-0000-0000-0000000000"
                + String(name.asciiValue!, radix: 16)
        )!
    }

    private func name(_ id: UUID) -> String { String(UnicodeScalar(id.uuid.15)) }

    private func exercises(_ text: String) -> [PlanExercise] {
        text.split(separator: " ").map { item in
            let characters = Array(item)
            return PlanExercise(
                exerciseId: id(characters[0]),
                sets: characters[1].wholeNumberValue!,
                repRange: .hypertrophy,
                restSeconds: 90,
                supersetGroup: characters.count > 2 ? characters[3].wholeNumberValue : nil
            )
        }
    }

    private func day(_ name: String, _ text: String = "a3", id: UUID? = nil) -> TrainingDay {
        TrainingDay(id: id ?? self.id(name.first!), name: name, exercises: exercises(text))
    }

    private func version(_ days: [TrainingDay], after seconds: Double = 0) -> PlanVersion {
        PlanVersion(createdAt: Self.start.addingTimeInterval(seconds), days: days)
    }

    private func diff(_ old: [TrainingDay], _ new: [TrainingDay]) -> [PlanDayDiff] {
        version(new).changes(since: version(old))
    }

    private func dayChanges(_ old: [PlanExercise], _ new: [PlanExercise]) -> PlanDayChanges? {
        let result = diff(
            [TrainingDay(id: id("P"), name: "Push", exercises: old)],
            [TrainingDay(id: id("P"), name: "Push", exercises: new)]
        )
        guard case .changed(let changes)? = result.first else { return nil }
        return changes
    }

    /// "+d3" added, "-b" removed, "b>c" replaced, "a 3>4" sets, "a @1>3" moved.
    private func describe(_ changes: PlanDayChanges?) -> [String] {
        (changes?.exercises ?? []).map { change in
            switch change {
            case .added(let exercise): return "+\(name(exercise.exerciseId))\(exercise.sets)"
            case .removed(let exercise): return "-\(name(exercise.exerciseId))"
            case .changed(let exerciseId, let replaced, let fields, let move):
                var text = replaced.map { "\(name($0))>" } ?? ""
                text += name(exerciseId)
                for case .workingSets(let old, let new) in fields { text += " \(old)>\(new)" }
                if let move { text += " @\(move.old)>\(move.new)" }
                return text
            }
        }
    }

    // MARK: - Exercises

    @Test(
        "reports added, removed, replaced, moved and changed exercises",
        arguments: [
            ("a3 b3", "a3 b3 c4", ["+c4"]),
            ("a3 b3 c3", "a3 c3", ["-b"]),
            // The next exercises only move up or down because of the change, so they are not reported.
            ("a3 b3", "c3 a3 b3", ["+c3"]),
            ("a3 b3 c3", "a3 d3 c3", ["b>d"]),
            ("a3 b3 c3", "a3 d4 c3", ["b>d 3>4"]),
            // Without exactly one candidate per place it is unknown what replaced what.
            ("a3 b3", "a3 c3 d3", ["+c3", "+d3", "-b"]),
            ("a3 b3 c3", "b3 c3 d3", ["+d3", "-a"]),
            ("a3 b3", "a3 b4", ["b 3>4"]),
            ("a3 b3 c3 d3", "d3 a3 b3 c3", ["d @4>1"]),
            ("a3 b3 c3 d3", "b3 c3 d3 a3", ["a @1>4"]),
            ("a3 b3 c3", "c3 b3 a3", ["c @3>1", "a @1>3"]),
            ("a3 b3 c3", "c4 a3 b3", ["c 3>4 @3>1"]),
            // The same exercise twice on a day is matched in its order.
            ("a3 b3 a4", "a3 b3 a5", ["a 4>5"]),
            ("a3 a4", "a3", ["-a"]),
            ("", "a3", ["+a3"]),
            ("a3", "", ["-a"]),
        ]
    )
    func exerciseChanges(old: String, new: String, expected: [String]) {
        #expect(describe(dayChanges(exercises(old), exercises(new))) == expected)
    }

    @Test("lists every changed setting with its old and new value")
    func fieldChanges() {
        let old = PlanExercise(exerciseId: id("a"), sets: 3, repRange: .hypertrophy)
        let new = PlanExercise(
            exerciseId: id("a"),
            sets: 4,
            repRange: .strength,
            restSeconds: 120,
            note: "Slow",
            warmUpSets: 2
        )

        #expect(
            dayChanges([old], [new])?.exercises == [
                .changed(
                    exerciseId: id("a"),
                    replacedExerciseId: nil,
                    fields: [
                        .warmUpSets(old: 0, new: 2),
                        .workingSets(old: 3, new: 4),
                        .repRange(old: .hypertrophy, new: .strength),
                        .rest(old: nil, new: 120),
                        .note(old: nil, new: "Slow"),
                    ],
                    move: nil
                )
            ]
        )
    }

    @Test("an empty note is no note")
    func emptyNote() {
        var new = exercises("a3")
        new[0].note = " "

        #expect(dayChanges(exercises("a3"), new) == nil)
    }

    // MARK: - Supersets

    @Test(
        "reports the supersets only when their members changed",
        arguments: [
            ("a3 b3 c3", "a3/1 b3/1 c3", ["ab"]),
            ("a3/1 b3/1 c3", "a3 b3 c3", []),
            ("a3/1 b3/1 c3", "a3/1 b3/1 c3/1", ["abc"]),
            ("a3/1 b3/1 c3", "a3/2 b3/2 c3", nil),
            ("a3 b3", "a3/1 b3", nil),
            // Removing an exercise or replacing it already explains the change.
            ("a3/1 b3/1 c3", "a3 c3", nil),
            ("a3/1 b3/1", "a3/1 d3/1", nil),
            ("a3/1 b3/1", "a3/1 b3/1 c3/1", ["abc"]),
        ] as [(String, String, [String]?)]
    )
    func supersetChanges(old: String, new: String, expected: [String]?) {
        let supersets = dayChanges(exercises(old), exercises(new))?.supersets

        #expect(supersets?.map { $0.map(name).joined() } == expected)
    }

    // MARK: - Days

    @Test("identical days are no change")
    func noChange() {
        #expect(diff([day("Push"), day("Legs")], [day("Push"), day("Legs")]).isEmpty)
    }

    @Test("reports added days in their place and removed days last")
    func addedAndRemovedDays() {
        #expect(
            diff([day("Push"), day("Legs")], [day("Arms"), day("Legs", "a4")]) == [
                .added(day("Arms")),
                .changed(
                    PlanDayChanges(
                        name: "Legs",
                        exercises: [
                            .changed(
                                exerciseId: id("a"),
                                replacedExerciseId: nil,
                                fields: [.workingSets(old: 3, new: 4)],
                                move: nil
                            )
                        ]
                    )
                ),
                .removed(day("Push")),
            ]
        )
    }

    @Test("a day with the same id and another name is renamed")
    func renamedDay() {
        #expect(
            diff([day("Push")], [day("Chest", id: id("P"))])
                == [.changed(PlanDayChanges(name: "Chest", oldName: "Push"))]
        )
    }

    @Test("only the day that was moved is reported as moved")
    func movedDay() {
        #expect(
            diff([day("Push"), day("Legs"), day("Arms")], [day("Arms"), day("Push"), day("Legs")])
                == [.changed(PlanDayChanges(name: "Arms", move: PlanMove(old: 3, new: 1)))]
        )
    }

    @Test("days with new ids, as in an AI proposal, are matched by their name in order")
    func matchesByName() {
        let old = [day("Upper", "a3", id: id("1")), day("Upper", "b3", id: id("2"))]
        let new = [day(" Upper ", "a3", id: id("3")), day("Upper", "b3", id: id("4"))]

        #expect(diff(old, new).isEmpty)
    }

    @Test("a day keeps its id match although another day now has its old name")
    func idWinsOverName() {
        let old = [day("Push", "a3", id: id("1"))]
        let new = [day("Push", "b3", id: id("2")), day("Chest", "a3", id: id("1"))]

        #expect(
            diff(old, new) == [
                .added(new[0]), .changed(PlanDayChanges(name: "Chest", oldName: "Push")),
            ]
        )
    }

    // MARK: - History

    @Test("the history starts with the newest version and compares each with the one before")
    func history() {
        let first = version([day("Push")])
        let second = version([day("Push"), day("Legs")], after: 60)
        let third = version([day("Push"), day("Legs")], after: 120)

        let history = Plan(name: "Plan", versions: [second, first, third]).history

        #expect(history.map(\.version) == [third, second, first])
        #expect(history.map(\.number) == [3, 2, 1])
        #expect(history.map(\.changes) == [[], [.added(day("Legs"))], nil])
    }

    @Test("versions with the same time keep their stored order")
    func historyWithEqualTimes() {
        let first = version([day("Push")])
        let second = version([day("Legs")])

        #expect(
            Plan(name: "Plan", versions: [first, second]).history.map(\.version) == [second, first]
        )
    }
}
