import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Finished and past workouts")
@MainActor
struct WorkoutReviewTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeSession(weight: Double = 60, startedAt: Date? = nil, variantId: UUID = UUID()) -> WorkoutSession {
        WorkoutSession(
            startedAt: startedAt ?? fixedNow,
            durationSeconds: 3600,
            exercises: [
                SessionExercise(
                    variantId: variantId,
                    note: "Seat 4",
                    sets: [WorkoutSet(type: .working, weight: weight, reps: 8)]
                )
            ]
        )
    }

    // MARK: - Read-only and edit mode

    @Test("A past workout cannot be changed until editing starts")
    func viewModeIgnoresChanges() {
        let session = makeSession()
        var editing = SessionEditing(session: session)

        editing.session.exercises[0].sets[0].weight = 100
        editing.session.exercises[0].note = nil

        #expect(!editing.isEditing)
        #expect(editing.session == session)
        #expect(editing.commit() == nil)
    }

    @Test("Saving returns the changed workout and goes back to view mode")
    func commitKeepsChanges() {
        var editing = SessionEditing(session: makeSession())

        editing.begin()
        editing.session.exercises[0].sets[0].weight = 62.5
        let changed = editing.commit()

        #expect(changed?.exercises[0].sets[0].weight == 62.5)
        #expect(editing.session == changed)
        #expect(!editing.isEditing)
    }

    @Test("Cancelling restores the last saved state")
    func cancelRestoresSavedState() {
        var editing = SessionEditing(session: makeSession())
        editing.begin()
        editing.session.exercises[0].sets[0].weight = 62.5
        _ = editing.commit()

        editing.begin()
        editing.session.exercises[0].sets.removeAll()
        editing.cancel()

        #expect(editing.session.exercises[0].sets.map(\.weight) == [62.5])
        #expect(!editing.isEditing)
    }

    @Test("Saving without changes stores nothing")
    func commitWithoutChanges() {
        var editing = SessionEditing(session: makeSession())
        editing.begin()
        #expect(editing.commit() == nil)
        #expect(!editing.isEditing)
    }

    // MARK: - Completion summary

    @Test("The completed workout is compared with the stored history")
    func completedWorkoutUsesHistory() throws {
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { fixedNow })
        let exercise = store.saveExercise(Exercise(name: "Squat"))
        let variant = store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Barbell"))
        store.saveSession(makeSession(startedAt: fixedNow.addingTimeInterval(-86_400), variantId: variant.id))
        let session = makeSession(weight: 62.5, variantId: variant.id)
        store.saveSession(session)

        let completed = CompletedWorkout(session: session, title: "Legs", store: store)

        #expect(completed.summary.tonnage == 500)
        #expect(completed.summary.improvedExerciseCount == 1)
        #expect(completed.summary.exercises.first?.improvements.first == .moreWeight(from: 60, to: 62.5))
    }

    @Test("A workout is titled after its plan day, also when a newer plan version exists")
    func workoutTitleUsesPlanDay() throws {
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { fixedNow })
        let day = TrainingDay(name: "Upper A")
        let version = PlanVersion(createdAt: fixedNow, days: [day])
        store.createPlan(name: "Plan", initialVersion: version)
        var session = makeSession()
        #expect(store.workoutTitle(for: session) == String(localized: "Free workout"))

        session.planVersionId = version.id
        session.trainingDayId = day.id
        #expect(store.workoutTitle(for: session) == "Upper A")

        session.trainingDayId = UUID()
        #expect(store.workoutTitle(for: session) == String(localized: "Workout"))
    }

    // MARK: - Set descriptions

    @Test("Logged sets are described with load, repetitions, distance and time")
    func loggedSetDescriptions() {
        func text(_ set: WorkoutSet, _ kind: WeightKind = .absolute) -> String {
            AppFormatting.formatLoggedSet(set, kind: kind, unit: .kg)
        }
        #expect(text(WorkoutSet(type: .working, weight: 60, reps: 8)) == "60 kg × 8")
        #expect(text(WorkoutSet(type: .working, weight: 20, reps: 8), .assisted) == "−20 kg × 8")
        #expect(text(WorkoutSet(type: .working, distanceMeters: 400, durationSeconds: 125)) == "400 m · 2:05")
    }
}
