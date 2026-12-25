import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Import of repeated ids")
struct ImportRepeatedIdTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("an id that an imported snapshot contains twice is stored once, with its first entry")
    func storesRepeatedIdOnce() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let gym = Gym(name: "First gym")
        let exercise = Exercise(name: "First exercise")
        let variant = Variant(exerciseId: exercise.id, equipment: "Barbell")
        let plan = Plan(name: "First plan")
        let session = WorkoutSession(startedAt: fixedNow)
        let bodyWeight = BodyWeightEntry(measuredAt: fixedNow, weight: 80)

        store.mergeImportedSnapshot(
            GymDataSnapshot(
                gyms: [gym, Gym(id: gym.id, name: "Second gym")],
                exercises: [exercise, Exercise(id: exercise.id, name: "Second exercise")],
                variants: [
                    variant, Variant(id: variant.id, exerciseId: exercise.id, equipment: "Machine"),
                ],
                plans: [plan, Plan(id: plan.id, name: "Second plan")],
                sessions: [
                    session,
                    WorkoutSession(id: session.id, startedAt: fixedNow, durationSeconds: 60),
                ],
                bodyWeights: [
                    bodyWeight,
                    BodyWeightEntry(id: bodyWeight.id, measuredAt: fixedNow, weight: 90),
                ]
            )
        )

        #expect(store.lastError == nil)
        #expect(store.snapshot.gyms.map(\.name) == ["First gym"])
        #expect(store.snapshot.exercises.map(\.name) == ["First exercise"])
        #expect(store.snapshot.variants.map(\.equipment) == ["Barbell"])
        #expect(store.snapshot.plans.map(\.name) == ["First plan"])
        #expect(store.snapshot.sessions.map(\.durationSeconds) == [nil])
        #expect(store.snapshot.bodyWeights.map(\.weight) == [80])
    }
}
