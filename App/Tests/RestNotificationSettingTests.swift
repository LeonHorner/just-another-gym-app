import AVFoundation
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
        arguments: [RestNotificationSound.standard, .bell, .silent]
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

    private func sound(_ settings: RestNotificationSettings) -> UNNotificationSound? {
        LiveRestNotificationScheduler.content(exerciseName: "Row", settings: settings).sound
    }

    @Test("only the silent notification has no sound")
    func contentSound() {
        #expect(sound(RestNotificationSettings(sound: .standard)) == .default)
        #expect(sound(RestNotificationSettings(sound: .silent)) == nil)
    }

    @Test(
        "every other sound is a file of the app",
        arguments: [
            RestNotificationSound.bell, .gong, .boxing, .whistle, .countdown, .soft,
        ]
    )
    func soundFiles(chosen: RestNotificationSound) throws {
        let settings = RestNotificationSettings(sound: chosen)
        let fileName = try #require(settings.soundFileName)
        #expect(Bundle.main.url(forResource: fileName, withExtension: nil) != nil)
        #expect(sound(settings) != nil)
        #expect(sound(settings) != .default)
    }

    @Test("the own sound can be chosen once there is one, and is kept with its name")
    func customSoundIsStored() throws {
        let suiteName = "test.restSound.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(!RestNotificationSettings.stored(in: defaults).sounds.contains(.custom))

        let settings = RestNotificationSettings(
            sound: .custom,
            customSound: CustomRestSound(fileName: "copy.caf", title: "Airhorn")
        )
        settings.store(in: defaults)
        let restored = RestNotificationSettings.stored(in: defaults)
        #expect(restored == settings)
        #expect(restored.sounds.contains(.custom))
        #expect(restored.soundFileName == "copy.caf")
        #expect(sound(restored) != .default)
    }

    /// Writes a tone as compressed audio, which iOS does not accept for a notification.
    private func writeTone(seconds: Double, to url: URL) throws {
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 22_050,
                AVNumberOfChannelsKey: 1,
            ]
        )
        defer { file.close() }
        let frames = AVAudioFrameCount(seconds * 22_050)
        let buffer = try #require(
            AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames)
        )
        buffer.frameLength = frames
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<Int(frames) { samples[index] = sin(Float(index) * 0.1) * 0.5 }
        try file.write(from: buffer)
    }

    @Test(
        "an own sound becomes a file below 30 seconds that iOS accepts and replaces the earlier one",
        arguments: [(2.0, 2.0), (40.0, 29.0)]
    )
    func importsSound(seconds: Double, expected: Double) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let target = folder.appending(path: "Sounds")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("old".utf8).write(to: target.appending(path: "old.caf"))
        let source = folder.appending(path: "Air horn.m4a")
        try writeTone(seconds: seconds, to: source)

        let sound = try CustomRestSound.importing(source, into: target)

        #expect(sound.title == "Air horn")
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: target.path()) == [sound.fileName]
        )
        let file = try AVAudioFile(forReading: target.appending(path: sound.fileName))
        #expect(file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM)
        #expect(abs(Double(file.length) / file.fileFormat.sampleRate - expected) < 0.2)
    }

    @Test("a file that is no audio is refused and the earlier sound stays")
    func refusesOtherFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let target = folder.appending(path: "Sounds")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("old".utf8).write(to: target.appending(path: "old.caf"))
        let source = folder.appending(path: "text.mp3")
        try Data("no audio".utf8).write(to: source)

        #expect(throws: (any Error).self) {
            try CustomRestSound.importing(source, into: target)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path()) == ["old.caf"])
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
