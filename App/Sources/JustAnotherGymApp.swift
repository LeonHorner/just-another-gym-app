import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var launch: AppLaunch
    @State private var preferences = AppPreferences()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        _launch = State(initialValue: AppLaunch())
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch launch.state {
                case .ready(let store, let health):
                    RootTabView()
                        .dismissesKeyboardOnOutsideTap()
                        .environment(store)
                        .environment(health)
                        .onChange(of: scenePhase, initial: true) { _, phase in
                            if phase == .active { health.sync() }
                        }
                        .modelContainer(store.modelContainer)
                case .failed(let details):
                    DataRecoveryView(
                        details: details,
                        copiesOfDataFiles: {
                            try launch.copiesOfDataFiles(
                                in: FileManager.default.temporaryDirectory.appending(
                                    path: "unreadable-data"
                                )
                            )
                        },
                        retry: { launch.retry() },
                        startWithEmptyData: { launch.startWithEmptyData() }
                    )
                }
            }
            .environment(preferences)
            .environment(\.tracksBodyWeight, preferences.tracksBodyWeight)
            .preferredColorScheme(preferences.appearance.colorScheme)
            .environment(\.locale, preferences.effectiveLocale)
        }
    }
}
