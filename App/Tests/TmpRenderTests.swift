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
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(to: ResolvedLanguage(language: .german, preferredLanguages: ["de"]))
        defer { AppLocalization.shared.update(to: old) }
        let store = GymStore.makePreviewStore(populated: true)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for n in 0..<3 {
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert
            window.overrideUserInterfaceStyle = n == 1 ? .dark : .light
            window.rootViewController = UIHostingController(rootView: Host(store: store, showsPlates: n == 2).environment(store).tint(Color.accentColor))
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(3))
            try await shoot(n)
            window.isHidden = true
        }
    }
}

private struct Host: View {
    let store: GymStore
    let showsPlates: Bool
    @State private var isPresented = false
    var body: some View {
        StatisticsView()
            .onAppear { isPresented = true }
            .sheet(isPresented: $isPresented) {
                if showsPlates {
                    PlateSetPickerSheet(gymId: store.snapshot.gyms.first?.id ?? UUID(), variantId: UUID())
                } else {
                    BodyWeightEditorSheet(entry: nil, store: store)
                }
            }
    }
}
