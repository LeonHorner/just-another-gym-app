import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

private final class DraftTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ initial: Date) {
        self.current = initial
    }

    func now() -> Date {
        lock.withLock { current }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(seconds) }
    }
}

@MainActor
@Suite("Active workout draft persistence")
struct ActiveWorkoutPersistenceTests {
    @Test("draft store round-trips exercises, sets, rest timer, and clears cleanly")
    func draftStoreRoundTripAndClear() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("draft-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let draftStore = ActiveWorkoutDraftStore(fileURL: tempURL)
        #expect(draftStore.load() == nil)

        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(90)
        let exId = UUID()
        let varId = UUID()
        let draft = ActiveWorkoutDraft(
            sessionId: UUID(),
            title: "Push",
            planVersionId: UUID(),
            trainingDayId: UUID(),
            gymId: UUID(),
            startedAt: start,
            selectedExerciseIndex: 0,
            exercises: [
                ActiveExerciseItem(
                    exerciseId: exId,
                    variantId: varId,
                    repRange: .hypertrophy,
                    plannedSets: 2,
                    restSeconds: 90,
                    supersetGroup: 1,
                    note: "Pause at bottom",
                    isSkipped: false,
                    isPlanned: true,
                    rationale: .stagnationDetected(sessionsWithoutProgress: 3),
                    sets: [
                        ActiveSetRow(type: .warmUp, weight: 30, reps: 8, isCompleted: true),
                        ActiveSetRow(
                            type: .working,
                            weight: 60,
                            reps: 10,
                            rir: 2,
                            suggestedWeight: 60,
                            suggestedReps: 10,
                            isCompleted: true
                        ),
                        ActiveSetRow(
                            type: .working,
                            weight: 60,
                            reps: 9,
                            suggestedWeight: 60,
                            suggestedReps: 10,
                            isCompleted: false
                        ),
                    ],
                    previousSets: [WorkoutSet(type: .working, weight: 57.5, reps: 10)]
                )
            ],
            restTimerState: .running(
                context: RestTimerContext(
                    exerciseName: "Bench Press",
                    setLabel: "Set 2",
                    targetSummary: "60 kg × 10"
                ),
                endDate: end,
                totalSeconds: 90
            )
        )

        draftStore.save(draft)
        let loaded = try #require(draftStore.load())
        #expect(loaded == draft)

        draftStore.clear()
        #expect(draftStore.load() == nil)
    }

    @Test(
        "reopening workout preserves elapsed duration and restores running or expired rest timer by timestamp"
    )
    func restoreWorkoutDurationAndRestTimer() throws {
        let clock = DraftTestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { clock.now() })
        let ex = store.saveExercise(Exercise(name: "Chest Press", primaryMuscles: ["Chest"]))
        _ = store.saveVariant(
            Variant(exerciseId: ex.id, gymAvailability: .allGyms, equipment: "Machine")
        )
        let day = TrainingDay(
            name: "Push",
            exercises: [
                PlanExercise(exerciseId: ex.id, sets: 2, repRange: .hypertrophy, restSeconds: 90)
            ]
        )

        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        let runningContext = RestTimerContext(
            exerciseName: "Chest Press",
            setLabel: "Set 2",
            targetSummary: "60 kg × 10"
        )
        let runningEnd = clock.now().addingTimeInterval(90)
        let draftWhileRunning = vm.makeDraft(
            restTimerState: .running(context: runningContext, endDate: runningEnd, totalSeconds: 90)
        )

        // Simulate app closed for 30 seconds: timer should still have 60 s left and workout elapsed = 30 s.
        clock.advance(by: 30)
        let restoredVM = ActiveWorkoutViewModel.restore(
            from: draftWhileRunning,
            now: { clock.now() }
        )
        let restoredTimer = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler()
        )
        restoredTimer.restorePersistedState(
            draftWhileRunning.restTimerState,
            sessionId: restoredVM.sessionId
        )

        #expect(restoredVM.exercises[0].sets[0].isCompleted == true)
        #expect(restoredVM.exercises[0].sets[0].weight == 60)
        #expect(restoredVM.buildSession().durationSeconds == 30)
        #expect(restoredTimer.remainingSeconds == 60)
        if case .running = restoredTimer.state {
            // Expected
        } else {
            Issue.record("Expected running rest timer after 30 s")
        }

        // Simulate app closed past rest end (total 120 s elapsed): rest timer transitions to .finished, duration = 120 s.
        clock.advance(by: 90)
        let expiredTimer = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler()
        )
        expiredTimer.restorePersistedState(
            draftWhileRunning.restTimerState,
            sessionId: restoredVM.sessionId
        )
        #expect(restoredVM.buildSession().durationSeconds == 120)
        #expect(expiredTimer.state == .finished(context: runningContext))
        #expect(expiredTimer.remainingSeconds == 0)
    }

    @Test("restore clamps out-of-bounds selectedExerciseIndex safely")
    func restoreClampsSelectedIndex() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let draft = ActiveWorkoutDraft(
            sessionId: UUID(),
            title: "Upper",
            planVersionId: nil,
            trainingDayId: nil,
            gymId: nil,
            startedAt: now,
            selectedExerciseIndex: 5,
            exercises: [
                ActiveExerciseItem(
                    exerciseId: UUID(),
                    variantId: nil,
                    repRange: .hypertrophy,
                    plannedSets: 1,
                    restSeconds: 90
                )
            ],
            restTimerState: .idle
        )
        let restored = ActiveWorkoutViewModel.restore(from: draft, now: { now })
        #expect(restored.selectedExerciseIndex == 0)
    }

    @Test(
        "rest timer emits state changes on start, adjust, finish, and cancel, but not on endWorkoutLiveActivity"
    )
    func restTimerEmitsStateChangesForPersistence() {
        let clock = DraftTestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let timer = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler()
        )
        var recorded: [RestTimerState] = []
        timer.onStateChanged = { recorded.append($0) }

        let sessionId = UUID()
        let context = RestTimerContext(
            exerciseName: "Squat",
            setLabel: "Set 2",
            targetSummary: "100 kg × 5"
        )

        timer.startTimer(sessionId: sessionId, context: context, seconds: 60)
        #expect(recorded.count == 1)
        if case .running = recorded[0] {
            // Expected
        } else {
            Issue.record("Expected .running after startTimer")
        }

        timer.adjust(by: 30, sessionId: sessionId)
        #expect(recorded.count == 2)
        if case .running(_, let endDate, _) = recorded[1] {
            #expect(endDate == clock.now().addingTimeInterval(90))
        } else {
            Issue.record("Expected .running after adjust")
        }

        clock.advance(by: 91)
        timer.evaluateTick()
        #expect(recorded.count == 3)
        #expect(recorded[2] == .finished(context: context))

        timer.cancelAndDismiss()
        #expect(recorded.count == 4)
        #expect(recorded[3] == .idle)

        timer.endWorkoutLiveActivity()
        #expect(recorded.count == 4)
    }
}
