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

    @Test("An exercise is added with the values of the last time")
    func addExercise() {
        let added = UUID()
        func past(days: Double, weight: Double) -> WorkoutSession {
            WorkoutSession(
                startedAt: Date(timeIntervalSince1970: 1_800_000_000 - days * 86_400),
                exercises: [
                    SessionExercise(
                        variantId: added,
                        sets: [WorkoutSet(type: .warmUp, weight: 20, reps: 8), WorkoutSet(type: .working, weight: weight, reps: 10)]
                    )
                ]
            )
        }
        var editing = SessionEditing(session: makeSession())
        editing.begin()
        editing.addExercise(variantId: added, history: [past(days: 9, weight: 40), past(days: 2, weight: 45)])

        let entry = editing.commit()?.exercises.last
        #expect(entry?.variantId == added)
        #expect(entry?.sets == [WorkoutSet(type: .working, weight: 45, reps: 10)])
    }

    @Test("Sets and exercises without values are not saved")
    func emptyEntriesAreLeftOut() {
        let session = makeSession()
        var editing = SessionEditing(session: session)
        editing.begin()
        editing.session.exercises[0].sets.append(WorkoutSet(type: .working))
        editing.addExercise(variantId: UUID(), history: [])

        #expect(editing.commit()?.exercises == session.exercises)
    }

    @Test("Warm-up sets do not count as numbered sets")
    func workingSetNumbers() {
        let sets = [WorkoutSet(type: .warmUp), WorkoutSet(type: .working), WorkoutSet(type: .working)]
        #expect(SessionEditing.workingSetNumber(at: 1, in: sets) == 1)
        #expect(SessionEditing.workingSetNumber(at: 2, in: sets) == 2)
    }

    @Test("Variants are sorted and found by exercise and equipment")
    func variantOptions() {
        let bench = Exercise(name: "Bench Press")
        let row = Exercise(name: "Row")
        let variants = [(row, "Own cable"), (bench, "Own dumbbell"), (bench, "Own barbell")].map {
            Variant(exerciseId: $0.0.id, gymAvailability: .allGyms, gymIds: [], equipment: $0.1)
        }

        let options = VariantOption.sorted(variants, exercises: [row, bench])

        #expect(options.map(\.displayName) == ["Bench Press · Own barbell", "Bench Press · Own dumbbell", "Row · Own cable"])
        #expect(VariantOption.search(options, query: "bench dumb").map(\.id) == [variants[1].id])
        #expect(VariantOption.search(options, query: " ") == options)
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
        #expect(store.workoutTitle(for: session) == String(appLocalized: "Free workout"))

        session.planVersionId = version.id
        session.trainingDayId = day.id
        #expect(store.workoutTitle(for: session) == "Upper A")

        session.trainingDayId = UUID()
        #expect(store.workoutTitle(for: session) == String(appLocalized: "Workout"))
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
