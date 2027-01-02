import Foundation
import GymCore
import SwiftData
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Planned workouts")
struct PlannedWorkoutTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStore() throws -> GymStore {
        GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { [fixedNow] in fixedNow }
        )
    }

    /// A store with one exercise that can be trained at every gym.
    private func makeFixture() throws -> (store: GymStore, exercise: Exercise, variant: Variant) {
        let store = try makeStore()
        let exercise = store.saveExercise(Exercise(name: "Chest Press"))
        let variant = store.saveVariant(
            Variant(exerciseId: exercise.id, gymAvailability: .allGyms, equipment: "Machine")
        )
        return (store, exercise, variant)
    }

    private func aWorkout(
        name: String = "Hotel",
        day: String? = nil,
        gymId: UUID? = nil,
        exerciseId: UUID = UUID()
    ) -> PlannedWorkout {
        PlannedWorkout(
            name: name,
            day: day.flatMap { CalendarDay($0) },
            gymId: gymId,
            note: "Short",
            exercises: [
                PlanExercise(
                    exerciseId: exerciseId,
                    sets: 2,
                    repRange: .strength,
                    restSeconds: 45,
                    supersetGroup: 1,
                    note: "Slow",
                    warmUpSets: 1
                ),
                PlanExercise(
                    exerciseId: exerciseId,
                    sets: 3,
                    repRange: .endurance,
                    supersetGroup: 1
                ),
            ],
            createdAt: fixedNow
        )
    }

    // MARK: - Storage

    @Test("a planned workout is stored, rescheduled and deleted without a plan")
    func storage() throws {
        let store = try makeStore()
        var workout = aWorkout(day: "2027-01-20", gymId: UUID())
        store.savePlannedWorkout(workout)
        #expect(store.snapshot.plannedWorkouts == [workout])
        #expect(!store.isEmptyFirstLaunch)

        workout.day = CalendarDay("2027-01-22")
        workout.exercises.removeLast()
        store.savePlannedWorkout(workout)
        #expect(store.snapshot.plannedWorkouts == [workout])

        workout.day = nil
        store.savePlannedWorkout(workout)
        #expect(store.snapshot.plannedWorkouts == [workout])

        store.deletePlannedWorkout(id: workout.id)
        #expect(store.snapshot.plannedWorkouts.isEmpty)
        #expect(
            try store.modelContainer.mainContext.fetchCount(
                FetchDescriptor<SchemaV13.SDPlannedWorkoutExercise>()
            ) == 0
        )
    }

    @Test("A store created with SchemaV12 keeps its sessions and accepts planned workouts")
    func migratesFromSchemaV12() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let session = WorkoutSession(
            startedAt: fixedNow,
            exercises: [
                SessionExercise(
                    variantId: UUID(),
                    sets: [WorkoutSet(type: .working, weight: 60, reps: 8)]
                )
            ]
        )
        do {
            let schema = Schema(versionedSchema: SchemaV12.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makeSessionModel(session))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { [fixedNow] in fixedNow }
        )
        #expect(store.snapshot.sessions == [session])
        #expect(store.snapshot.plannedWorkouts.isEmpty)

        let workout = aWorkout()
        store.savePlannedWorkout(workout)
        #expect(store.lastError == nil)
        #expect(store.snapshot.plannedWorkouts == [workout])
    }

    @Test("planned workouts and session names come back from a backup, which changes no stored one")
    func backup() throws {
        let source = try makeStore()
        let workout = aWorkout(day: "2027-01-20")
        source.savePlannedWorkout(workout)
        let session = WorkoutSession(name: "Hotel", startedAt: fixedNow, durationSeconds: 60)
        source.saveSession(session, completing: workout.id)
        let data = try source.exportBackupJSON()

        let target = try makeStore()
        var changed = workout
        changed.name = "Changed"
        target.savePlannedWorkout(changed)
        target.mergeImportedSnapshot(try target.previewBackup(data).document.snapshot)
        #expect(target.snapshot.plannedWorkouts == [changed])
        #expect(target.snapshot.sessions == [session])

        target.deletePlannedWorkout(id: workout.id)
        target.mergeImportedSnapshot(try target.previewBackup(data).document.snapshot)
        #expect(target.snapshot.plannedWorkouts == source.snapshot.plannedWorkouts)
    }

    @Test(
        "deleting a gym clears it, deleting all plans keeps the workout, deleting all data does not"
    )
    func relatedDeletions() throws {
        let store = try makeStore()
        let gym = try #require(store.addGym(name: "Main"))
        store.savePlannedWorkout(aWorkout(gymId: gym.id))
        store.saveSession(WorkoutSession(name: "Hotel", startedAt: fixedNow))

        store.deleteGym(id: gym.id)
        store.deleteAllPlans()
        #expect(store.snapshot.plannedWorkouts.map(\.gymId) == [nil])

        store.deleteAllData()
        #expect(store.snapshot.plannedWorkouts.isEmpty)
        #expect(
            try store.modelContainer.mainContext.fetchCount(
                FetchDescriptor<SchemaV13.SDSessionName>()
            ) == 0
        )
    }

    // MARK: - Workout

    @Test("a planned workout is guided, completes itself and leaves the plan cycle unchanged")
    func workout() throws {
        let (store, exercise, variant) = try makeFixture()
        let days = [TrainingDay(name: "Push"), TrainingDay(name: "Pull")]
        let plan = store.createPlan(
            name: "Plan",
            initialVersion: PlanVersion(createdAt: fixedNow, days: days)
        )
        let cycle = store.cycleStatus(of: plan)
        let planned = aWorkout(day: "2027-01-15", exerciseId: exercise.id)
        store.savePlannedWorkout(planned)

        let started = ActiveWorkoutViewModel.startPlannedWorkout(planned, gymId: nil, store: store)
        #expect(started.exercises.map(\.repRange) == [.strength, .endurance])
        #expect(started.exercises[0].restSeconds == 45)
        #expect(started.exercises[0].sets.map(\.type) == [.warmUp, .working, .working])

        // The app may be closed during the workout.
        let draft = try JSONDecoder().decode(
            ActiveWorkoutDraft.self,
            from: JSONEncoder().encode(started.makeDraft(restTimerState: .idle))
        )
        let vm = ActiveWorkoutViewModel.restore(from: draft, now: store.now)
        vm.applyLanguageChange()
        #expect(vm.title == "Hotel")
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 20,
            reps: 8,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 1,
            weight: 60,
            reps: 8,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        let session = try #require(vm.saveSession(to: store))

        #expect(store.workoutTitle(for: session) == "Hotel")
        #expect(store.snapshot.plannedWorkouts.map(\.completedSessionId) == [session.id])
        #expect(store.cycleStatus(of: plan) == cycle)
        // It counts for the suggestions of every later workout.
        #expect(
            store.history(forVariant: variant.id, onTrainingDay: days[0].id).first?.first?.weight
                == 60
        )

        store.deletePlannedWorkout(id: planned.id)
        #expect(store.snapshot.sessions == [session])
        #expect(store.workoutTitle(for: session) == "Hotel")

        store.deleteSession(id: session.id)
        #expect(
            try store.modelContainer.mainContext.fetchCount(
                FetchDescriptor<SchemaV13.SDSessionName>()
            ) == 0
        )
    }

    @Test("a planned workout that is deleted during its session does not come back")
    func deletedDuringSession() throws {
        let store = try makeStore()
        let planned = aWorkout()
        store.savePlannedWorkout(planned)
        store.deletePlannedWorkout(id: planned.id)
        store.saveSession(
            WorkoutSession(name: "Hotel", startedAt: fixedNow),
            completing: planned.id
        )

        #expect(store.snapshot.plannedWorkouts.isEmpty)
        #expect(store.snapshot.sessions.count == 1)
    }

    // MARK: - Editor

    @Test("the draft needs a name, trims its texts and leaves out empty ones")
    func draft() {
        let original = PlannedWorkoutDraft(PlannedWorkout(name: "", createdAt: fixedNow))
        var draft = original
        #expect(!draft.isValid)
        #expect(!draft.hasChanges(from: original))

        draft.name = " Hotel "
        draft.note = "  "
        let exerciseId = UUID()
        _ = draft.plan.addExercise(exerciseId, toDay: 0)
        draft.plan.days[0].exercises[0].note = " Slow "
        #expect(draft.isValid)
        #expect(draft.hasChanges(from: original))
        #expect(draft.result.name == "Hotel")
        #expect(draft.result.note == nil)
        #expect(draft.result.exercises.map(\.note) == ["Slow"])
        #expect(draft.result.exercises.map(\.exerciseId) == [exerciseId])
    }

    @Test("days can be chosen from today on, and a passed one stays possible")
    func selectableDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let today = calendar.startOfDay(for: fixedNow)
        let passed = try #require(CalendarDay("2026-12-20"))

        func range(_ chosen: CalendarDay?) -> ClosedRange<Date> {
            PlannedWorkoutDraft.selectableDays(
                today: fixedNow,
                chosen: chosen,
                calendar: calendar
            )
        }
        #expect(range(nil).lowerBound == today)
        #expect(range(passed).lowerBound == passed.start(in: calendar))
        #expect(range(passed).upperBound == range(nil).upperBound)
    }

    // MARK: - Calendar

    @Test("the calendar shows open workouts on their day and reaches the last one")
    func calendar() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let may = aWorkout(day: "2027-05-03")
        var done = aWorkout(day: "2027-01-20")
        done.completedAt = fixedNow

        let planned = TrainingCalendarModel.plannedWorkouts(
            from: [may, done, aWorkout()],
            calendar: calendar
        )
        let day = try #require(CalendarDay("2027-05-03")).start(in: calendar)
        #expect(planned == [day: [may]])

        let months = TrainingCalendarModel.months(
            now: fixedNow,
            sessions: [],
            plannedDays: Array(planned.keys),
            calendar: calendar
        )
        #expect(months.last == CalendarDay("2027-05-01")?.start(in: calendar))
    }
}
