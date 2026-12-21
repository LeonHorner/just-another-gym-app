import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

actor FakeNotificationScheduler: RestNotificationScheduling {
    var requestedCount = 0
    var scheduledEvents: [(id: String, name: String, seconds: TimeInterval)] = []
    var cancelledIds: [String] = []

    func requestAuthorizationIfNeeded() async -> Bool {
        requestedCount += 1
        return true
    }

    func scheduleRestFinished(id: String, exerciseName: String, fireIn seconds: TimeInterval) async {
        scheduledEvents.append((id, exerciseName, seconds))
    }

    func cancelRestNotification(id: String) async {
        cancelledIds.append(id)
    }

    func snapshot() -> (requested: Int, scheduled: Int, cancelled: Int) {
        (requestedCount, scheduledEvents.count, cancelledIds.count)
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
        let context = RestTimerContext(exerciseName: "Chest Press", setLabel: "Set 2", targetSummary: "60 × 10")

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

    @Test("superset rest suppression cancels prior timer without starting a new one")
    func suppressRestAfterSupersetA() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scheduler = FakeNotificationScheduler()
        let controller = RestTimerController(now: { now }, scheduler: scheduler)
        let sessionId = UUID()
        var permissionFlag = true

        controller.handleWorkingSetEvent(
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

        controller.handleWorkingSetEvent(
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

        controller.handleWorkingSetEvent(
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
}
