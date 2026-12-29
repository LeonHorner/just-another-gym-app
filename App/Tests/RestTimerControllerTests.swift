import Foundation
import GymCore
import Observation
import Testing

@testable import JustAnotherGymApp

actor FakeNotificationScheduler: RestNotificationScheduling {
    var requestedCount = 0
    var scheduledEvents: [(id: String, name: String, seconds: TimeInterval)] = []
    var scheduledSounds: [RestNotificationSound] = []
    var cancelledIds: [String] = []

    func requestAuthorizationIfNeeded() async -> Bool {
        requestedCount += 1
        return true
    }

    func scheduleRestFinished(
        id: String,
        exerciseName: String,
        fireIn seconds: TimeInterval,
        settings: RestNotificationSettings
    ) async {
        scheduledEvents.append((id, exerciseName, seconds))
        scheduledSounds.append(settings.sound)
    }

    func obstacle(hasExplained: Bool) async -> RestNotificationObstacle? { nil }

    func cancelRestNotification(id: String) async {
        cancelledIds.append(id)
    }

    func snapshot() -> (requested: Int, scheduled: Int, cancelled: Int) {
        (requestedCount, scheduledEvents.count, cancelledIds.count)
    }
}

/// Behaves like ActivityKit with a slow system: every call suspends before it takes effect.
actor FakeLiveActivityHost: WorkoutLiveActivityHosting {
    private(set) var running: [WorkoutLiveActivityReference]
    private(set) var requestCount = 0
    private(set) var latestState: RestTimerAttributes.ContentState?
    private(set) var latestStaleDate: Date?

    init(running: [WorkoutLiveActivityReference] = []) {
        self.running = running
    }

    func runningActivities() async -> [WorkoutLiveActivityReference] {
        await Task.yield()
        return running
    }

    func request(sessionId: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async
    {
        await Task.yield()
        requestCount += 1
        latestState = state
        latestStaleDate = staleDate
        running.append(
            WorkoutLiveActivityReference(id: "activity-\(requestCount)", sessionId: sessionId)
        )
    }

    func update(id: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async {
        await Task.yield()
        latestState = state
        latestStaleDate = staleDate
    }

    func end(id: String) async {
        await Task.yield()
        running.removeAll { $0.id == id }
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ initial: Date) {
        self.current = initial
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        current = current.addingTimeInterval(seconds)
    }
}

@MainActor
@Suite("RestTimerController")
struct RestTimerControllerTests {
    @Test("transitions from running to persistent finished state and extends cleanly")
    func runningToFinishedAndExtend() {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { clock.now() }, scheduler: scheduler)
        let sessionId = UUID()
        let context = RestTimerContext(
            exerciseName: "Chest Press",
            setLabel: "Set 2",
            targetSummary: "60 × 10"
        )

        controller.startTimer(sessionId: sessionId, context: context, seconds: 60)
        #expect(controller.remainingSeconds == 60)

        clock.advance(by: 61)
        controller.evaluateTick()
        #expect(controller.state == .finished(context: context))
        #expect(controller.finishedAnnouncementCount == 1)

        controller.adjust(by: 30, sessionId: sessionId)
        #expect(controller.remainingSeconds == 30)
        if case .running = controller.state {
            // Expected
        } else {
            Issue.record("Expected timer to re-enter running state after extending from finished")
        }
    }

    @Test("The notification names the new next exercise when it changes during the rest")
    func nextExerciseChangesDuringRest() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { clock.now() }, scheduler: scheduler)
        let context = RestTimerContext(exerciseName: "Row", setLabel: "Set 1/3", targetSummary: "")
        controller.startTimer(sessionId: UUID(), context: context, seconds: 90)
        while await scheduler.scheduledEvents.isEmpty { await Task.yield() }
        clock.advance(by: 30)

        for name in ["Row", "Curl"] {
            controller.updateNextExercise(
                LiveActivityWorkoutSnapshot(
                    exerciseName: name,
                    setLabel: "Set 1/3",
                    targetSummary: "20 kg × 10",
                    completedSets: 3,
                    totalSets: 9,
                    canCheckOff: true,
                    isWorkoutComplete: false
                )
            )
        }
        while await scheduler.scheduledEvents.count < 2 { await Task.yield() }

        let events = await scheduler.scheduledEvents
        #expect(events.map(\.name) == ["Row", "Curl"])
        #expect(events.last?.seconds == 60)
    }

    @Test("superset rest suppression cancels prior timer without starting a new one")
    func suppressRestAfterSupersetA() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { now }, scheduler: scheduler)
        let sessionId = UUID()
        var permissionFlag = true

        controller.handleSetRestEvent(
            sessionId: sessionId,
            event: CompletedSetRestEvent(
                exerciseName: "Row",
                nextSetLabel: "Set 1",
                targetSummary: "50 × 10",
                restSeconds: 90,
                suppressRest: false
            ),
            hasRequestedPermission: permissionFlag,
            onMarkPermissionRequested: { permissionFlag = true }
        )
        #expect(controller.remainingSeconds == 90)

        controller.handleSetRestEvent(
            sessionId: sessionId,
            event: CompletedSetRestEvent(
                exerciseName: "Press",
                nextSetLabel: "Set 2",
                targetSummary: "60 × 10",
                restSeconds: 90,
                suppressRest: true
            ),
            hasRequestedPermission: permissionFlag,
            onMarkPermissionRequested: { permissionFlag = true }
        )
        #expect(controller.state == .idle)
    }

    @Test("first rest start triggers one-time permission explanation")
    func firstRestRequestsExplanationOnce() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { now }, scheduler: scheduler)
        var requested = false

        controller.handleSetRestEvent(
            sessionId: UUID(),
            event: CompletedSetRestEvent(
                exerciseName: "Squat",
                nextSetLabel: "Set 2",
                targetSummary: "100 × 8",
                restSeconds: 120,
                suppressRest: false
            ),
            hasRequestedPermission: requested,
            onMarkPermissionRequested: { requested = true }
        )
        #expect(controller.showNotificationExplanation == true)
        #expect(requested == true)
    }

    @Test("remainingSeconds updates each second and triggers Observation tracking")
    func remainingSecondsObservationTicksEverySecond() {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { clock.now() }, scheduler: scheduler)
        let context = RestTimerContext(
            exerciseName: "Bench Press",
            setLabel: "Set 2",
            targetSummary: "80 × 8"
        )

        controller.startTimer(sessionId: UUID(), context: context, seconds: 60)
        #expect(controller.remainingSeconds == 60)

        final class ObservationFlag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = false
            func mark() { lock.withLock { value = true } }
            func get() -> Bool { lock.withLock { value } }
        }
        let flag = ObservationFlag()
        withObservationTracking {
            _ = controller.remainingSeconds
        } onChange: {
            flag.mark()
        }

        clock.advance(by: 1)
        controller.evaluateTick()
        #expect(controller.remainingSeconds == 59)
        #expect(flag.get() == true)

        clock.advance(by: 1)
        controller.evaluateTick()
        #expect(controller.remainingSeconds == 58)

        controller.cancelAndDismiss()
        #expect(controller.remainingSeconds == 0)
    }

    @Test(
        "cancelAndDismiss keeps workout Live Activity snapshot while endWorkoutLiveActivity clears it"
    )
    func persistentSnapshotLifecycle() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { now }, scheduler: scheduler)
        let sessionId = UUID()
        let snapshot = LiveActivityWorkoutSnapshot(
            exerciseName: "Chest Press",
            setLabel: "Set 1",
            targetSummary: "60 kg × 10",
            completedSets: 0,
            totalSets: 3,
            canCheckOff: true,
            isWorkoutComplete: false
        )

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot)
        #expect(controller.lastWorkoutSnapshot == snapshot)

        controller.startTimer(
            sessionId: sessionId,
            context: RestTimerContext(
                exerciseName: "Chest Press",
                setLabel: "Set 2",
                targetSummary: "60 kg × 10"
            ),
            seconds: 90
        )
        #expect(controller.remainingSeconds == 90)

        // Skipping/cancelling rest returns to idle while keeping the workout snapshot alive.
        controller.cancelAndDismiss()
        #expect(controller.state == .idle)
        #expect(controller.remainingSeconds == 0)
        #expect(controller.lastWorkoutSnapshot == snapshot)

        // Ending the workout clears the snapshot completely.
        controller.endWorkoutLiveActivity()
        #expect(controller.lastWorkoutSnapshot == nil)
    }

    // MARK: - Single Live Activity

    private func snapshot(completedSets: Int = 0) -> LiveActivityWorkoutSnapshot {
        LiveActivityWorkoutSnapshot(
            exerciseName: "Chest Press",
            setLabel: "Set 1/3",
            targetSummary: "60 kg × 10",
            completedSets: completedSets,
            totalSets: 3,
            canCheckOff: true,
            isWorkoutComplete: false
        )
    }

    private let restContext = RestTimerContext(
        exerciseName: "Chest Press",
        setLabel: "Set 2/3",
        targetSummary: "60 × 10"
    )

    @Test(
        "concurrent snapshot and timer changes request exactly one Live Activity with the latest state"
    )
    func concurrentUpdatesCreateOneActivity() async {
        let host = FakeLiveActivityHost()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let controller = RestTimerController(
            now: { now },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )
        let sessionId = UUID()

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot())
        controller.syncWorkoutLiveActivity(
            sessionId: sessionId,
            snapshot: snapshot(completedSets: 1)
        )
        controller.startTimer(sessionId: sessionId, context: restContext, seconds: 60)
        await controller.waitForLiveActivity()

        #expect(await host.running.map(\.sessionId) == [sessionId.uuidString])
        #expect(await host.requestCount == 1)
        #expect(await host.latestState?.phase == .resting)
        #expect(await host.latestState?.completedSets == 1)
    }

    @Test(
        "a language change updates the Live Activity and reschedules the notification for the same end"
    )
    func languageChangeDuringRest() async {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let host = FakeLiveActivityHost()
        let scheduler = FakeNotificationScheduler()
        let localization = AppLocalization(
            ResolvedLanguage(language: .english, preferredLanguages: [])
        )
        let controller = RestTimerController(
            now: { clock.now() },
            scheduler: scheduler,
            liveActivityHost: host,
            localization: localization
        )
        let sessionId = UUID()
        controller.syncWorkoutLiveActivity(
            sessionId: sessionId,
            snapshot: snapshot(completedSets: 1)
        )
        controller.startTimer(sessionId: sessionId, context: restContext, seconds: 60)
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.languageCode == "en")
        let endDate = await host.latestState?.endDate
        while await scheduler.scheduledEvents.isEmpty { await Task.yield() }

        clock.advance(by: 20)
        localization.update(to: ResolvedLanguage(language: .german, preferredLanguages: []))
        var german = snapshot(completedSets: 1)
        german.exerciseName = "Brustpresse"
        controller.applyLanguageChange(
            sessionId: sessionId,
            snapshot: german,
            renamedExercises: ["Chest Press": "Brustpresse"]
        )
        await controller.waitForLiveActivity()
        while await scheduler.scheduledEvents.count < 2 { await Task.yield() }

        #expect(await host.latestState?.languageCode == "de")
        #expect(await host.latestState?.exerciseName == "Brustpresse")
        #expect(await host.latestState?.phase == .resting)
        #expect(await host.latestState?.endDate == endDate)
        #expect(await scheduler.scheduledEvents.last?.name == "Brustpresse")
        #expect(await scheduler.scheduledEvents.last?.seconds == 40)
    }

    @Test("a Live Activity started by an older app version can still be read")
    func contentStateWithoutLanguage() throws {
        let json = """
            {"exerciseName": "Row", "setLabel": "Set 1/3", "targetSummary": "", "completedSets": 0, "totalSets": 3,
            "canCheckOff": false, "phase": "ready", "endDate": 0, "totalSeconds": 1}
            """
        let state = try JSONDecoder().decode(
            RestTimerAttributes.ContentState.self,
            from: Data(json.utf8)
        )
        #expect(state.languageCode == nil)
        #expect(state.suggestionSummary == nil)
    }

    @Test("the Live Activity keeps the suggestion before, during and after a rest")
    func contentStateCarriesSuggestion() async {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let host = FakeLiveActivityHost()
        let controller = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )
        let sessionId = UUID()
        var snapshot = self.snapshot()
        snapshot.suggestionSummary = "80 kg × 8"

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot)
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.phase == .ready)
        #expect(await host.latestState?.suggestionSummary == "80 kg × 8")

        let context = RestTimerContext(
            exerciseName: "Row",
            setLabel: "Set 2/3",
            targetSummary: "82.5 kg × 8"
        )
        controller.startTimer(sessionId: sessionId, context: context, seconds: 60)
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.phase == .resting)
        #expect(await host.latestState?.suggestionSummary == "80 kg × 8")

        clock.advance(by: 60)
        controller.evaluateTick()
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.phase == .restFinished)
        #expect(await host.latestState?.suggestionSummary == "80 kg × 8")
    }

    @Test("the suggestion button of the Live Activity reaches the active workout")
    func useSuggestionIntentCallsTheBridge() async throws {
        let previous = LiveActivityActionBridge.onUseSuggestion
        defer { LiveActivityActionBridge.onUseSuggestion = previous }
        var used = 0
        LiveActivityActionBridge.onUseSuggestion = { used += 1 }

        _ = try await UseSuggestionIntent().perform()

        #expect(used == 1)
    }

    @Test("an update keeps the activity of the current session and ends duplicates and leftovers")
    func updateEndsStrayActivities() async {
        let sessionId = UUID()
        let host = FakeLiveActivityHost(running: [
            WorkoutLiveActivityReference(id: "old", sessionId: UUID().uuidString),
            WorkoutLiveActivityReference(id: "current", sessionId: sessionId.uuidString),
            WorkoutLiveActivityReference(id: "duplicate", sessionId: sessionId.uuidString),
        ])
        let controller = RestTimerController(
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot())
        await controller.waitForLiveActivity()

        #expect(await host.running.map(\.id) == ["current"])
        #expect(await host.requestCount == 0)
    }

    @Test("ending the workout right after an update ends every activity")
    func endingRemovesAllActivities() async {
        let sessionId = UUID()
        let host = FakeLiveActivityHost(running: [
            WorkoutLiveActivityReference(id: "old", sessionId: UUID().uuidString),
            WorkoutLiveActivityReference(id: "current", sessionId: sessionId.uuidString),
        ])
        let controller = RestTimerController(
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot())
        controller.endWorkoutLiveActivity()
        await controller.waitForLiveActivity()

        #expect(await host.running.isEmpty)
    }

    // MARK: - Rest that ends while the app is suspended

    @Test("a Live Activity is out of date exactly at the end of a running rest and never otherwise")
    func staleDateIsTheEndOfTheRest() async {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(start)
        let host = FakeLiveActivityHost()
        let controller = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )
        let sessionId = UUID()

        controller.startTimer(sessionId: sessionId, context: restContext, seconds: 60)
        await controller.waitForLiveActivity()
        #expect(await host.latestStaleDate == start.addingTimeInterval(60))

        controller.adjust(by: 15, sessionId: sessionId)
        await controller.waitForLiveActivity()
        #expect(await host.latestStaleDate == start.addingTimeInterval(75))

        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot())
        await controller.waitForLiveActivity()
        #expect(await host.latestStaleDate == start.addingTimeInterval(75))

        clock.advance(by: 75)
        controller.evaluateTick()
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.phase == .restFinished)
        #expect(await host.latestStaleDate == nil)

        controller.cancelAndDismiss()
        await controller.waitForLiveActivity()
        #expect(await host.latestState?.phase == .ready)
        #expect(await host.latestStaleDate == nil)
    }

    @Test(
        "only a running rest that is out of date is shown as finished",
        arguments: [
            (LiveActivityPhase.resting, false, LiveActivityPhase.resting),
            (.resting, true, .restFinished),
            (.ready, true, .ready),
            (.restFinished, true, .restFinished),
            (.workoutComplete, true, .workoutComplete),
        ]
    )
    func displayedPhase(
        phase: LiveActivityPhase,
        isStale: Bool,
        expected: LiveActivityPhase
    ) {
        let state = RestTimerAttributes.ContentState(
            exerciseName: "Row",
            setLabel: "Set 1/3",
            targetSummary: "60 kg × 10",
            completedSets: 1,
            totalSets: 3,
            canCheckOff: true,
            phase: phase,
            endDate: Date(timeIntervalSince1970: 1_800_000_000),
            totalSeconds: 60
        )
        var expectedState = state
        expectedState.phase = expected

        #expect(state.displayed(isStale: isStale) == expectedState)
    }

    @Test(
        "extending a rest that ended while the app was suspended starts a new one",
        arguments: [60.0, 200.0]
    )
    func extendAfterUnnoticedEnd(elapsed: TimeInterval) async {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(start)
        let host = FakeLiveActivityHost()
        let controller = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )
        let sessionId = UUID()
        controller.startTimer(sessionId: sessionId, context: restContext, seconds: 60)

        clock.advance(by: elapsed)
        controller.adjust(by: 15, sessionId: sessionId)
        await controller.waitForLiveActivity()

        #expect(controller.remainingSeconds == 15)
        #expect(await host.latestState?.phase == .resting)
        #expect(await host.latestState?.endDate == start.addingTimeInterval(elapsed + 15))
    }

    // MARK: - Restart and announcement

    @Test("a rest can be started again after it was skipped")
    func restartAfterSkip() async {
        let host = FakeLiveActivityHost()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let controller = RestTimerController(
            now: { now },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: host
        )
        let sessionId = UUID()
        controller.syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot())
        controller.startTimer(sessionId: sessionId, context: restContext, seconds: 60)
        controller.cancelAndDismiss()

        controller.handleSetRestEvent(
            sessionId: sessionId,
            event: CompletedSetRestEvent(
                exerciseName: "Chest Press",
                nextSetLabel: "Set 2/3",
                targetSummary: "60 × 10",
                restSeconds: 120,
                suppressRest: false
            ),
            hasRequestedPermission: true,
            onMarkPermissionRequested: {}
        )
        await controller.waitForLiveActivity()

        #expect(controller.remainingSeconds == 120)
        #expect(await host.latestState?.phase == .resting)
        #expect(await host.running.count == 1)
    }

    @Test(
        "announces a finished rest only when the end is seen live",
        arguments: [(60.0, 1), (62.0, 1), (63.0, 0), (600.0, 0)]
    )
    func announcesOnlyLiveFinish(elapsed: TimeInterval, expectedAnnouncements: Int) {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let controller = RestTimerController(
            now: { clock.now() },
            scheduler: FakeNotificationScheduler(),
            liveActivityHost: FakeLiveActivityHost()
        )
        controller.startTimer(sessionId: UUID(), context: restContext, seconds: 60)

        clock.advance(by: elapsed)
        controller.evaluateTick()

        #expect(controller.state == .finished(context: restContext))
        #expect(controller.finishedAnnouncementCount == expectedAnnouncements)
    }
}
