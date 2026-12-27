import Foundation
import Testing

@testable import GymCore

@Suite("Combining variants of one machine")
struct VariantMergeTests {
    private let press = Exercise(name: "Leg Press")
    private let north = Gym(name: "North")
    private let south = Gym(name: "South")

    private func variant(
        gyms: [Gym],
        kind: WeightKind = .absolute,
        settings: String = "",
        name: String? = nil
    ) -> Variant {
        Variant(
            exerciseId: press.id,
            gymIds: gyms.map(\.id),
            equipment: "Machine",
            weightKind: kind,
            settings: settings,
            name: name
        )
    }

    private func session(_ day: Double, _ uses: (Variant, Double)...) -> WorkoutSession {
        WorkoutSession(
            startedAt: Date(timeIntervalSince1970: day * 86_400),
            exercises: uses.map {
                SessionExercise(
                    variantId: $0.0.id,
                    sets: [WorkoutSet(type: .working, weight: $0.1, reps: 10)]
                )
            }
        )
    }

    private func snapshot(
        _ variants: [Variant],
        sessions: [WorkoutSession] = [],
        gyms: [Gym]? = nil
    ) -> GymDataSnapshot {
        GymDataSnapshot(
            gyms: gyms ?? [north, south],
            exercises: [press],
            variants: variants,
            sessions: sessions
        )
    }

    @Test("all sets and gyms belong to the kept variant, and nothing else changes")
    func combinesHistory() throws {
        let first = variant(gyms: [north])
        let second = variant(gyms: [south])
        let unrelated = variant(gyms: [south])
        let sessions = [
            session(1, (first, 80)), session(2, (second, 90)), session(3, (unrelated, 50)),
            session(4, (first, 85), (second, 95)),
        ]
        let before = snapshot([first, second, unrelated], sessions: sessions)

        let after = try #require(before.mergingVariants([first.id, second.id], into: second.id))

        #expect(after.variants.map(\.id) == [second.id, unrelated.id])
        #expect(after.variants[0].gymIds == [south.id, north.id])
        #expect(after.variants[1] == unrelated)
        #expect(after.sessions.map(\.id) == sessions.map(\.id))
        #expect(
            after.sessions.map { $0.exercises.map(\.sets) }
                == sessions.map { $0.exercises.map(\.sets) }
        )
        #expect(
            after.sessions.workingSetHistory(ofVariant: second.id, onTrainingDay: nil)
                .map { $0.map(\.weight) } == [[80], [90], [85, 95]]
        )
        #expect(after.workoutCount(ofVariants: [second.id]) == 3)
        #expect(after.exercises == before.exercises)
    }

    @Test("the kept variant takes over only what it has not set, and no machine setting is lost")
    func keepsOwnValues() throws {
        var kept = variant(gyms: [north], settings: "Seat 4")
        kept.weightStep = 5
        kept.setup = "Own setup"
        var other = variant(gyms: [south], settings: "Pad 2", name: "Technogym")
        other.weightStep = 2.5
        other.setup = "Other setup"
        other.execution = "Other execution"
        let same = variant(gyms: [north], settings: "Seat 4\nPad 2", name: "Matrix")

        let after = try #require(
            snapshot([kept, other, same])
                .mergingVariants([kept.id, other.id, same.id], into: kept.id)
        )

        let result = try #require(after.variants.first)
        #expect(result.name == "Technogym")
        #expect(result.settings == "Seat 4\nPad 2")
        #expect(result.weightStep == 5)
        #expect(result.setup == "Own setup")
        #expect(result.execution == "Other execution")
        #expect(result.gymIds == [north.id, south.id])
    }

    @Test("the plate set of each gym follows, and the one of the kept variant wins")
    func movesPlateSets() throws {
        let first = variant(gyms: [north])
        let second = variant(gyms: [south])
        let own = PlateSet(name: "Own", plates: [Plate(weight: 20)])
        let other = PlateSet(name: "Other", plates: [Plate(weight: 10)])
        var gyms = [north, south]
        for index in gyms.indices {
            gyms[index].savePlateSet(own)
            gyms[index].savePlateSet(other)
            gyms[index].assignPlateSet(other.id, toVariant: second.id)
        }
        gyms[0].assignPlateSet(own.id, toVariant: first.id)

        let after = try #require(
            snapshot([first, second], gyms: gyms)
                .mergingVariants([first.id, second.id], into: first.id)
        )

        #expect(
            after.gyms.map(\.plateSetAssignments) == [
                [PlateSetAssignment(variantId: first.id, plateSetId: own.id)],
                [PlateSetAssignment(variantId: first.id, plateSetId: other.id)],
            ]
        )
    }

    @Test("a single variant, an unknown one and different weight kinds or exercises are rejected")
    func rejectsOthers() {
        let first = variant(gyms: [north])
        let assisted = variant(gyms: [south], kind: .assisted)
        let foreign = Variant(exerciseId: UUID(), equipment: "Machine")
        let data = snapshot([first, assisted, foreign])

        #expect(data.mergingVariants([first.id], into: first.id) == nil)
        #expect(data.mergingVariants([first.id, UUID()], into: first.id) == nil)
        #expect(data.mergingVariants([first.id, assisted.id], into: first.id) == nil)
        #expect(data.mergingVariants([first.id, foreign.id], into: first.id) == nil)
        #expect(data.mergingVariants([first.id, assisted.id], into: foreign.id) == nil)
    }

    @Test("only variants of single gyms with a gym or a workout are offered")
    func candidates() {
        let assigned = variant(gyms: [north])
        let trained = variant(gyms: [])
        let unused = variant(gyms: [])
        var everywhere = variant(gyms: [])
        everywhere.gymAvailability = .allGyms
        let data = snapshot(
            [assigned, trained, unused, everywhere],
            sessions: [session(1, (trained, 80), (everywhere, 20))]
        )

        #expect(data.mergeCandidates(ofExercise: press.id) == [assigned, trained])
        #expect(data.mergeCandidates(ofExercise: UUID()).isEmpty)
    }

    @Test("the variant trained last is found, and the first one without a workout")
    func lastTrained() {
        let first = variant(gyms: [north])
        let second = variant(gyms: [south])
        let trained = snapshot(
            [first, second],
            sessions: [session(2, (second, 90)), session(1, (first, 80))]
        )

        #expect(trained.lastTrained(of: [first, second]) == second)
        #expect(trained.lastTrained(of: [first]) == first)
        #expect(snapshot([first, second]).lastTrained(of: [first, second]) == first)
        #expect(trained.lastTrained(of: []) == nil)
    }
}
