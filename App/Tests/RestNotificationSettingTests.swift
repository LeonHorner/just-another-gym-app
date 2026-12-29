import Foundation
import Testing
import UserNotifications

@testable import JustAnotherGymApp

@MainActor
@Suite("Rest notification setting")
struct RestNotificationSettingTests {
    private nonisolated static let start = Date(timeIntervalSince1970: 1_800_000_000)

    private let scheduler = FakeNotificationScheduler()
    private let context = RestTimerContext(
        exerciseName: "Row",
        setLabel: "Set 2/3",
        targetSummary: ""
    )

    private func makeController(
        _ settings: RestNotificationSettings,
        host: FakeLiveActivityHost = FakeLiveActivityHost()
    ) -> RestTimerController {
        RestTimerController(
            now: { Self.start },
            scheduler: scheduler,
            liveActivityHost: host,
            notificationSettings: settings
        )
    }

    /// Lets the tasks run that the controller started on the main actor.
    private func settle() async {
        for _ in 0..<100 { await Task.yield() }
    }

    @Test(
        "a rest schedules its notification with the chosen sound",
        arguments: RestNotificationSound.allCases
    )
    func schedulesWithSound(sound: RestNotificationSound) async {
        let controller = makeController(RestNotificationSettings(sound: sound))
        controller.startTimer(sessionId: UUID(), context: context, seconds: 90)
        while await scheduler.scheduledSounds.isEmpty { await Task.yield() }
        #expect(await scheduler.scheduledSounds == [sound])
    }

    @Test("without the notification, a rest runs with its Live Activity and schedules nothing")
    func offSchedulesNothing() async {
        let host = FakeLiveActivityHost()
        let controller = makeController(RestNotificationSettings(isOn: false), host: host)
        let sessionId = UUID()

        controller.startTimer(sessionId: sessionId, context: context, seconds: 90)
        controller.adjust(by: 15, sessionId: sessionId)
        await controller.waitForLiveActivity()
        await settle()

        #expect(controller.remainingSeconds == 105)
        #expect(await host.latestState?.phase == .resting)
        #expect(await scheduler.scheduledEvents.isEmpty)
    }

    @Test("without the notification, a restored rest schedules nothing")
    func offRestoresSilently() async {
        let controller = makeController(RestNotificationSettings(isOn: false))
        controller.restorePersistedState(
            .running(
                context: context,
                endDate: Self.start.addingTimeInterval(40),
                totalSeconds: 90
            ),
            sessionId: UUID()
        )
        await settle()
        #expect(controller.remainingSeconds == 40)
        #expect(await scheduler.scheduledEvents.isEmpty)
        controller.endWorkoutLiveActivity()
    }

    @Test(
        "turning it off cancels the pending notification, turning it on schedules the rest that is left"
    )
    func changesDuringRest() async {
        let controller = makeController(RestNotificationSettings())
        controller.startTimer(sessionId: UUID(), context: context, seconds: 90)
        while await scheduler.scheduledEvents.isEmpty { await Task.yield() }

        controller.applyNotificationSettings(RestNotificationSettings(isOn: false))
        while await scheduler.cancelledIds.isEmpty { await Task.yield() }
        #expect(await scheduler.scheduledEvents.count == 1)
        #expect(controller.remainingSeconds == 90)

        controller.applyNotificationSettings(RestNotificationSettings(sound: .silent))
        while await scheduler.scheduledEvents.count < 2 { await Task.yield() }
        #expect(await scheduler.scheduledEvents.last?.seconds == 90)
        #expect(await scheduler.scheduledSounds == [.standard, .silent])
    }

    @Test("a changed setting schedules nothing without a running rest")
    func changeWithoutRest() async {
        let controller = makeController(RestNotificationSettings(isOn: false))
        controller.applyNotificationSettings(RestNotificationSettings())
        await settle()
        #expect(await scheduler.scheduledEvents.isEmpty)
    }

    @Test(
        "the permission is explained only while the notification is on",
        arguments: [true, false]
    )
    func explanation(isOn: Bool) {
        let controller = makeController(RestNotificationSettings(isOn: isOn))
        var isMarked = false
        controller.handleSetRestEvent(
            sessionId: UUID(),
            event: CompletedSetRestEvent(
                exerciseName: "Row",
                nextSetLabel: "Set 2",
                targetSummary: "",
                restSeconds: 90,
                suppressRest: false
            ),
            hasRequestedPermission: false,
            onMarkPermissionRequested: { isMarked = true }
        )
        #expect(controller.showNotificationExplanation == isOn)
        #expect(isMarked == isOn)
        #expect(controller.remainingSeconds == 90)
    }

    @Test("only the silent notification has no sound")
    func contentSound() {
        #expect(
            LiveRestNotificationScheduler.content(exerciseName: "Row", sound: .standard).sound
                == .default
        )
        #expect(
            LiveRestNotificationScheduler.content(exerciseName: "Row", sound: .silent).sound == nil
        )
    }

    @Test(
        "names what keeps iOS from showing the notification",
        arguments: [
            (UNAuthorizationStatus.denied, false, RestNotificationObstacle.denied),
            (.denied, true, .denied),
            (.notDetermined, true, .notAsked),
            (.notDetermined, false, nil),
            (.authorized, true, nil),
        ] as [(UNAuthorizationStatus, Bool, RestNotificationObstacle?)]
    )
    func obstacle(
        status: UNAuthorizationStatus,
        hasExplained: Bool,
        expected: RestNotificationObstacle?
    ) {
        #expect(
            LiveRestNotificationScheduler.obstacle(status: status, hasExplained: hasExplained)
                == expected
        )
    }
}
