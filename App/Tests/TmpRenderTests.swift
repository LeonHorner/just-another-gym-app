import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func shoot(_ n: Int) async throws {
        try await Task.sleep(for: .seconds(2))
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(
            to: ResolvedLanguage(language: .german, preferredLanguages: ["de"]))
        defer { AppLocalization.shared.update(to: old) }
        let now = Date(timeIntervalSince1970: 1_798_282_800)
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { now })
        store.addGym(name: "Mein Gym", selectAsCurrent: true)
        _ = store.createPlan(
            name: "Push / Pull / Beine",
            initialVersion: PlanVersion(
                createdAt: now, days: [TrainingDay(name: "Beine"), TrainingDay(name: "Push")]))
        for d in [1.0, 3, 5] {
            store.saveSession(
                WorkoutSession(
                    startedAt: now.addingTimeInterval(-d * 86400), durationSeconds: 3600,
                    exercises: []))
        }
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: HomeView().environment(store).tint(Color.accentColor))
        window.makeKeyAndVisible()
        try await shoot(0)
        for (d, w) in [(5.0, 78.4), (2, 78.2)] {
            store.saveBodyWeight(
                BodyWeightEntry(measuredAt: now.addingTimeInterval(-d * 86400), weight: w))
        }
        try await shoot(1)
        window.rootViewController = UIHostingController(
            rootView: HomeView().environment(store).tint(Color.accentColor)
                .environment(\.dynamicTypeSize, .accessibility3))
        window.overrideUserInterfaceStyle = .dark
        try await shoot(2)
    }
}
