import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

private struct Host: View {
    @State private var shows = false
    var body: some View {
        Color.gray
            .task {
                try? await Task.sleep(for: .seconds(1))
                shows = true
            }
            .sheet(isPresented: $shows) { TrainingCalendarSheet() }
    }
}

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
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for (n, size) in [DynamicTypeSize.large, .accessibility3].enumerated() {
            let store = GymStore.makePreviewStore()
            let host = UIHostingController(
                rootView: Host().environment(store).environment(\.tracksBodyWeight, true)
                    .dynamicTypeSize(size))
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(4))
            try await shoot(n)
            window.isHidden = true
        }
    }
}
