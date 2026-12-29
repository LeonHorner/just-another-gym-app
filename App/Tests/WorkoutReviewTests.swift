import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Finished and past workouts")
@MainActor
struct WorkoutReviewTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeSession(weight: Double = 60, startedAt: Date? = nil, variantId: UUID = UUID())
        -> WorkoutSession
    {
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
                        sets: [
                            WorkoutSet(type: .warmUp, weight: 20, reps: 8),
                            WorkoutSet(type: .working, weight: weight, reps: 10),
                        ]
                    )
                ]
            )
        }
        var editing = SessionEditing(session: makeSession())
        editing.begin()
        editing.addExercise(
            variantId: added,
            history: [past(days: 9, weight: 40), past(days: 2, weight: 45)]
        )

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
        let sets = [
            WorkoutSet(type: .warmUp), WorkoutSet(type: .working), WorkoutSet(type: .working),
        ]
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

        #expect(
            options.map(\.displayName) == [
                "Bench Press · Own barbell", "Bench Press · Own dumbbell", "Row · Own cable",
            ]
        )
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
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercise = store.saveExercise(Exercise(name: "Squat"))
        let variant = store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Barbell"))
        store.saveSession(
            makeSession(startedAt: fixedNow.addingTimeInterval(-86_400), variantId: variant.id)
        )
        let session = makeSession(weight: 62.5, variantId: variant.id)
        store.saveSession(session)

        let completed = CompletedWorkout(session: session, title: "Legs", store: store)

        #expect(completed.summary.tonnage == 500)
        #expect(completed.summary.improvedExerciseCount == 1)
        #expect(
            completed.summary.exercises.first?.improvements.first == .moreWeight(from: 60, to: 62.5)
        )
    }

    // MARK: - Plan update

    /// A plan day with Squat and Row, three sets each, and a running workout of it.
    private func startPlanWorkout() throws -> (GymStore, Plan, ActiveWorkoutViewModel) {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercises = ["Squat", "Row"].map { store.saveExercise(Exercise(name: $0)) }
        for exercise in exercises {
            store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Barbell"))
        }
        let day = TrainingDay(
            name: "Legs",
            exercises: exercises.map {
                PlanExercise(exerciseId: $0.id, sets: 3, repRange: .hypertrophy)
            }
        )
        let version = PlanVersion(createdAt: fixedNow.addingTimeInterval(-86_400), days: [day])
        let plan = store.createPlan(name: "Plan", initialVersion: version)
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: version.id,
            gymId: nil,
            store: store
        )
        return (store, plan, vm)
    }

    private func complete(_ vm: ActiveWorkoutViewModel, store: GymStore) throws -> CompletedWorkout
    {
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        let session = try #require(vm.saveSession(to: store))
        return CompletedWorkout(
            session: session,
            title: vm.title,
            store: store
        )
    }

    @Test("A workout that followed the plan offers no update")
    func unchangedWorkoutOffersNoPlanUpdate() throws {
        let (store, _, vm) = try startPlanWorkout()

        #expect(try complete(vm, store: store).planUpdate == nil)
    }

    @Test("The changes of a workout become a new plan version")
    func changesBecomePlanVersion() throws {
        let (store, plan, vm) = try startPlanWorkout()
        vm.addWorkingSet(exerciseIndex: 0, store: store)
        vm.removeExercise(at: 1)
        let update = try #require(try complete(vm, store: store).planUpdate)
        let texts = update.changes.map {
            AppFormatting.planChangeText($0, exercises: store.snapshot.exercises)
        }
        #expect(
            texts == [
                String(appLocalized: "\("Squat"): \(4) instead of \(3) sets"),
                String(appLocalized: "\("Row") removed"),
            ]
        )

        store.applyPlanUpdate(update, reason: "Workout")

        let stored = try #require(store.snapshot.plans.first { $0.id == plan.id })
        #expect(stored.versions.count == 2)
        #expect(stored.latestVersion?.reason == "Workout")
        #expect(stored.latestVersion?.days.first?.exercises.map(\.sets) == [4])
        #expect(stored.versions.contains { $0.days == plan.versions[0].days })
        #expect(!update.isOpen(in: stored))
    }

    @Test("The saved workout offers the update until it is edited")
    func savedWorkoutOffersPlanUpdateUntilEdited() throws {
        let (store, _, vm) = try startPlanWorkout()
        vm.removeExercise(at: 1)
        let completed = try complete(vm, store: store)
        var session = try #require(store.snapshot.sessions.first)

        #expect(store.planUpdate(for: session) != nil)
        #expect(store.planUpdate(for: session) == completed.planUpdate)

        session.durationSeconds = 60
        store.saveSession(session)

        #expect(store.planUpdate(for: session) == nil)
    }

    @Test("Only the last workouts keep their arrangement, and deleting removes it")
    func arrangementsAreLimitedAndRemoved() throws {
        let userDefaults = try #require(UserDefaults(suiteName: "layouts-\(UUID().uuidString)"))
        let layouts = RecentWorkoutLayouts(userDefaults: userDefaults)
        let entry = WorkoutLayoutEntry(
            planIndex: 0,
            exerciseId: UUID(),
            workingSets: 3,
            hasLoggedWorkingSet: true,
            repRange: .hypertrophy,
            restSeconds: 90,
            supersetGroup: 1
        )
        let sessionIds = (0...RecentWorkoutLayouts.limit).map { _ in UUID() }
        for id in sessionIds {
            layouts.set([entry], of: id)
        }

        #expect(layouts.layout(of: sessionIds[0]).isEmpty)
        #expect(layouts.layout(of: sessionIds[1]) == [entry])

        layouts.set([], of: sessionIds[1])
        #expect(layouts.layout(of: sessionIds[1]).isEmpty)
        #expect(layouts.layout(of: sessionIds[2]) == [entry])

        layouts.removeAll()
        #expect(layouts.layout(of: sessionIds[2]).isEmpty)
    }

    @Test("Substituted, restored and added exercises keep their origin in the plan")
    func workoutLayoutKeepsOrigin() throws {
        let (store, _, vm) = try startPlanWorkout()
        let other = store.saveExercise(Exercise(name: "Other"))
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        vm.substituteExercise(at: 0, with: other.id, store: store)
        vm.removeExercise(at: 2)
        vm.restoreRemovedExercise()
        vm.addExercise(exerciseId: other.id, store: store)

        let layout = vm.workoutLayout()
        #expect(layout.map(\.planIndex) == [0, 0, 1, nil])
        #expect(layout.map(\.workingSets) == [1, 2, 3, 3])
        #expect(layout.map(\.hasLoggedWorkingSet) == [true, false, false, false])
    }

    @Test("A draft of an older app version without plan positions is not compared")
    func oldDraftHasNoLayout() throws {
        let (_, _, vm) = try startPlanWorkout()
        for index in vm.exercises.indices {
            vm.exercises[index].planIndex = nil
        }

        #expect(vm.workoutLayout().isEmpty)
    }

    @Test("A workout is titled after its plan day, also when a newer plan version exists")
    func workoutTitleUsesPlanDay() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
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
        #expect(
            text(WorkoutSet(type: .working, distanceMeters: 400, durationSeconds: 125))
                == "400 m · 2:05"
        )
    }

    @Test("Sets in short form repeat the weight only when it changes")
    func setsInShortForm() {
        func set(_ weight: Double?, _ reps: Int?, seconds: Int? = nil) -> WorkoutSet {
            WorkoutSet(type: .working, weight: weight, reps: reps, durationSeconds: seconds)
        }
        func text(_ sets: [WorkoutSet], _ kind: WeightKind = .absolute) -> String {
            AppFormatting.formatSets(sets, kind: kind, unit: .kg)
        }
        let bodyWeight = String(appLocalized: "BW")

        #expect(text([]) == "")
        #expect(
            text([set(60, 10), set(60, 9), set(55, 12), set(60, 8)])
                == "60 kg × 10 · 9, 55 kg × 12, 60 kg × 8"
        )
        #expect(text([set(nil, 12), set(5, 10)], .bodyweight) == "\(bodyWeight) × 12 · 10")
        // Nothing can be added to a set without repetitions or with a distance or time.
        #expect(text([set(60, nil), set(60, 8)]) == "60 kg × —, 60 kg × 8")
        #expect(
            text([set(60, 8), set(60, 8, seconds: 30), set(60, 8)])
                == "60 kg × 8, 60 kg × 8 · 0:30, 60 kg × 8"
        )
    }
}
