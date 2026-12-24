import Foundation
import Testing

@testable import GymCore

/// Exercises are named by letters: "a3 b3/1" is a with 3 sets, then b with 3 sets in superset 1.
@Suite("Plan update after a workout")
struct PlanUpdateTests {
    private let start = Date(timeIntervalSince1970: 1_796_000_000)
    private let planRange = RepRange(min: 6, max: 10)
    private let addedRange = RepRange(min: 8, max: 12)

    private func id(_ name: Character) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, name.asciiValue ?? 0))
    }

    private func name(_ id: UUID) -> String { String(UnicodeScalar(id.uuid.15)) }

    private func group(_ text: Substring) -> Int? {
        text.split(separator: "/").dropFirst().first.flatMap { Int($0) }
    }

    private func day(_ text: String, id dayId: UUID = UUID()) -> TrainingDay {
        TrainingDay(
            id: dayId,
            name: "Push",
            exercises: text.split(separator: " ").map { part in
                let characters = Array(part)
                return PlanExercise(
                    exerciseId: id(characters[0]),
                    sets: characters[1].wholeNumberValue ?? 0,
                    repRange: planRange,
                    restSeconds: 120,
                    supersetGroup: group(part),
                    note: "note \(characters[0])"
                )
            }
        )
    }

    /// "0a3" comes from plan position 0, "+x3" was added, a trailing "-" means that no working set was logged.
    private func workout(_ text: String) -> [WorkoutLayoutEntry] {
        text.split(separator: " ").map { part in
            let characters = Array(part)
            return WorkoutLayoutEntry(
                planIndex: characters[0].wholeNumberValue,
                exerciseId: id(characters[1]),
                workingSets: characters[2].wholeNumberValue ?? 0,
                hasLoggedWorkingSet: characters.last != "-",
                repRange: addedRange,
                restSeconds: 90,
                supersetGroup: group(part.last == "-" ? part.dropLast() : part)
            )
        }
    }

    private func plan(_ day: TrainingDay) -> Plan {
        Plan(
            name: "Plan",
            versions: [PlanVersion(createdAt: start, days: [day, TrainingDay(name: "Pull")])]
        )
    }

    private func detect(_ trained: String, day: TrainingDay, plan: Plan) -> PlanUpdate? {
        PlanUpdate.detect(
            planVersionId: plan.versions[0].id,
            trainingDayId: day.id,
            workout: workout(trained),
            plans: [plan]
        )
    }

    private func detect(_ planned: String, _ trained: String) -> PlanUpdate? {
        let day = day(planned)
        return detect(trained, day: day, plan: plan(day))
    }

    private func text(_ change: PlanChange) -> String {
        switch change.kind {
        case .substituted(let old, let new): "\(name(old))>\(name(new))"
        case .workingSets(let exercise, let old, let new): "\(name(exercise)) \(old)>\(new)"
        case .added(let exercise): "+\(name(exercise.exerciseId))\(exercise.sets)"
        case .removed(let exercise): "-\(name(exercise))"
        case .order(let exercises): "order " + exercises.map(name).joined()
        case .supersets(let groups):
            "supersets " + groups.map { $0.map(name).joined() }.joined(separator: ",")
        }
    }

    private func text(_ day: TrainingDay) -> String {
        day.exercises.map { exercise in
            "\(name(exercise.exerciseId))\(exercise.sets)"
                + (exercise.supersetGroup.map { "/\($0)" } ?? "")
        }.joined(separator: " ")
    }

    @Test(
        "no update without a structural difference",
        arguments: [
            ("a3 b3/1 c3/1", "0a3 1b3/1 2c3/1"),
            // The stored superset number does not matter.
            ("a3/1 b3/1 c3", "0a3/7 1b3/7 2c3"),
            // Supersets that the plan stored apart start as neighbors.
            ("a3/1 b3 c3/1", "0a3/1 1c3/1 2b3"),
            // Exercises that were not trained: changed sets, substituted, added, nothing trained at all.
            ("a3 b3", "0a3 1b2-"),
            ("a3 b3", "0a3 1x3-"),
            ("a3", "0a3 +x3-"),
            ("a3 b3", "0a3- +x3-"),
            // Another variant for the remaining sets.
            ("a3 b3", "0a1 0a2 1b3"),
            ("a3 b3", "0a1 0a2- 1b3"),
            ("a3/1 b3/1", "0a1 0a2/1 1b3/1"),
            // A substitute for the remaining sets that was never trained.
            ("a3 b3", "0a1 0x2- 1b3"),
            // A switch after the last planned set that was never trained.
            ("a3 b3", "0a3 0x1- 1b3"),
            ("a3 b3", "0a3 0a1- 1b3"),
        ]
    )
    func noDifference(planned: String, trained: String) {
        #expect(detect(planned, trained) == nil)
    }

    @Test(
        "detects the differences and takes over all of them",
        arguments: [
            ("a3 b3", "0a4 1b2", ["a 3>4", "b 3>2"], "a4 b2"),
            ("a3 b3", "0a3 +x2 1b3", ["+x2"], "a3 x2 b3"),
            ("a3 b3", "+x2 0a3 1b3", ["+x2"], "x2 a3 b3"),
            ("a3 b3 c3", "0a3 2c3", ["-b"], "a3 c3"),
            // Removing a partner ends the superset without an own change.
            ("a3/1 b3/1 c3", "0a3 2c3", ["-b"], "a3 c3"),
            ("a3 b3", "0x3 1b3", ["a>x"], "x3 b3"),
            // Substituted after a warm-up, then after a logged working set.
            ("a3 b3", "0a0- 0x3 1b3", ["a>x"], "x3 b3"),
            ("a3 b3", "0a1 0x2 1b3", ["a 3>1", "+x2"], "a1 x2 b3"),
            ("a3 b3 c3", "2c3 0a3 1b3", ["order cab"], "c3 a3 b3"),
            ("a3 b3 c3", "0a3 1b3/1 2c3/1", ["supersets bc"], "a3 b3/1 c3/1"),
            ("a3 b3/1 c3/1", "0a3 1b3 2c3", ["supersets "], "a3 b3 c3"),
            ("a3/1 b3/1 c3", "0a3 1b3/2 2c3/2", ["supersets bc"], "a3 b3/2 c3/2"),
            // The same exercise twice is compared by its position.
            ("a3 b3 a2", "0a3 1b3 2a4", ["a 2>4"], "a3 b3 a4"),
            (
                "a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3",
                ["c 3>4", "a>x", "+y2", "-b", "order cxd", "supersets xy"], "c4 x3/1 y2/1 d3"
            ),
        ]
    )
    func detected(planned: String, trained: String, changes: [String], updated: String) throws {
        let update = try #require(detect(planned, trained))
        #expect(update.changes.map(text) == changes)
        #expect(text(update.updatedDay(selectedIds: Set(update.changes.map(\.id)))) == updated)
    }

    @Test(
        "takes over only the selected changes",
        arguments: [
            ("a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3", ["a>x"], "x3 b3 c3 d3"),
            ("a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3", ["c 3>4", "+y2"], "a3 b3 y2 c4 d3"),
            ("a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3", ["order cxd"], "c3 a3 b3 d3"),
            ("a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3", ["-b"], "a3 c3 d3"),
            ("a3 b3 c3 d3", "2c4 0x3/1 +y2/1 3d3", ["supersets xy"], "a3 b3 c3 d3"),
            // A superset without the new order brings its exercises together.
            ("a3 b3 c3", "0a3/1 2c3/1 1b3", ["supersets ac"], "a3/1 c3/1 b3"),
            // Declining a removal keeps the superset.
            ("a3/1 b3/1 c3", "0a4 2c3", ["a 3>4"], "a4/1 b3/1 c3"),
        ]
    )
    func selected(planned: String, trained: String, accepted: [String], updated: String) throws {
        let update = try #require(detect(planned, trained))
        let selected = update.changes.filter { accepted.contains(text($0)) }
        #expect(selected.map(text) == accepted)
        #expect(text(update.updatedDay(selectedIds: Set(selected.map(\.id)))) == updated)
    }

    @Test("a substitute keeps the targets of the plan, an added exercise those of the workout")
    func targets() throws {
        let update = try #require(detect("a3", "0x3 +y2"))
        let exercises = update.updatedDay(selectedIds: [0, 1]).exercises
        #expect(
            exercises == [
                PlanExercise(
                    exerciseId: id("x"),
                    sets: 3,
                    repRange: planRange,
                    restSeconds: 120,
                    note: "note a"
                ),
                PlanExercise(exerciseId: id("y"), sets: 2, repRange: addedRange, restSeconds: 90),
            ]
        )
    }

    @Test("no update for free workouts, unknown plans and unknown positions")
    func noPlanDay() {
        let day = day("a3")
        let plan = plan(day)
        let version = plan.versions[0].id
        let trained = workout("0a4")
        #expect(
            PlanUpdate.detect(
                planVersionId: nil,
                trainingDayId: nil,
                workout: trained,
                plans: [plan]
            ) == nil
        )
        #expect(
            PlanUpdate.detect(
                planVersionId: UUID(),
                trainingDayId: day.id,
                workout: trained,
                plans: [plan]
            ) == nil
        )
        #expect(
            PlanUpdate.detect(
                planVersionId: version,
                trainingDayId: UUID(),
                workout: trained,
                plans: [plan]
            ) == nil
        )
        #expect(detect("5a4", day: day, plan: plan) == nil)
    }

    @Test("no update when the day was edited during the workout")
    func editedDuringWorkout() {
        let original = day("a3")
        var plan = plan(original)
        plan.versions.append(
            PlanVersion(createdAt: start.addingTimeInterval(60), days: [day("a5", id: original.id)])
        )
        #expect(detect("0a4", day: original, plan: plan) == nil)
    }

    @Test("a superset with a declined exercise changes nothing")
    func supersetWithDeclinedExercise() throws {
        let update = try #require(detect("a3 b3", "0a3/1 +x3/1 1b3"))
        #expect(update.changes.map(text) == ["+x3", "supersets ax"])

        #expect(!update.changesDay(selectedIds: [1]))
        #expect(update.changesDay(selectedIds: [0]))
    }

    @Test("the new version is based on the latest one and keeps its other days")
    func newVersion() throws {
        let day = day("a3")
        var plan = plan(day)
        let legs = TrainingDay(name: "Legs")
        plan.versions.append(
            PlanVersion(createdAt: start.addingTimeInterval(60), days: [legs, day])
        )
        let update = try #require(detect("0a4", day: day, plan: plan))
        let now = start.addingTimeInterval(120)

        let version = try #require(
            update.newVersion(of: plan, selectedIds: [0], createdAt: now, reason: "Updated")
        )

        #expect(update.planId == plan.id)
        #expect(version.createdAt == now)
        #expect(version.reason == "Updated")
        #expect(version.days.map(\.id) == [legs.id, day.id])
        #expect(text(version.days[1]) == "a4")
    }

    @Test("no version without a selection or after the day changed")
    func noNewVersion() throws {
        let original = day("a3")
        let plan = plan(original)
        let update = try #require(detect("0a4", day: original, plan: plan))
        var edited = plan
        edited.versions.append(
            PlanVersion(createdAt: start.addingTimeInterval(60), days: [day("a5", id: original.id)])
        )

        #expect(update.newVersion(of: plan, selectedIds: [], createdAt: start, reason: "") == nil)
        #expect(
            update.newVersion(of: edited, selectedIds: [0], createdAt: start, reason: "") == nil
        )
    }
}
