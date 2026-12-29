import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

private struct BlockedScheduler: RestNotificationScheduling {
    func requestAuthorizationIfNeeded() async -> Bool { false }
    func scheduleRestFinished(
        id: String,
        exerciseName: String,
        fireIn seconds: TimeInterval,
        settings: RestNotificationSettings
    ) async {}
    func cancelRestNotification(id: String) async {}
    func obstacle(hasExplained: Bool) async -> RestNotificationObstacle? { .denied }
}

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func shoot(_ number: Int) async throws {
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(number).req"))
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: "/tmp/shot\(number).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(
            to: ResolvedLanguage(language: .german, preferredLanguages: ["de"])
        )
        defer { AppLocalization.shared.update(to: old) }
        let defaults = UserDefaults(suiteName: "tmp.render")!
        let preferences = AppPreferences(userDefaults: defaults, defaultsDomain: "tmp.render")
        preferences.restNotification = RestNotificationSettings(sound: .boxing)
        let store = GymStore.makePreviewStore(populated: true)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)

        window.rootViewController = UIHostingController(
            rootView: SettingsView(openBackupImportTrigger: .constant(false))
                .environment(store).environment(preferences)
        )
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(3))
        try await shoot(0)

        window.rootViewController = UIHostingController(
            rootView: Form {
                Section("Training") {
                    RestNotificationRows(hasExplained: true, scheduler: BlockedScheduler())
                }
            }
            .environment(preferences)
        )
        try await Task.sleep(for: .seconds(3))
        try await shoot(1)
    }
}
