import ActivityKit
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
            .task {
                guard let rest = ProcessInfo.processInfo.environment["TMP_REST"].flatMap(Int.init)
                else { return }
                try? await Task.sleep(for: .seconds(2))
                for old in Activity<RestTimerAttributes>.activities {
                    await old.end(nil, dismissalPolicy: .immediate)
                }
                let state = RestTimerAttributes.ContentState(
                    exerciseName: "Beinpresse",
                    variantName: "Maschine",
                    setLabel: "Satz 2/3",
                    targetSummary: "60 kg × 8",
                    completedSets: 1,
                    totalSets: 15,
                    canCheckOff: true,
                    phase: .resting,
                    endDate: Date().addingTimeInterval(TimeInterval(rest)),
                    totalSeconds: rest,
                    languageCode: "de"
                )
                var note = "\(rest) end \(state.endDate.timeIntervalSince1970) "
                do {
                    _ = try Activity.request(
                        attributes: RestTimerAttributes(sessionId: "tmp"),
                        content: ActivityContent(state: state, staleDate: state.staleDate),
                        pushType: nil
                    )
                    note += "ok\n"
                } catch { note += "\(error)\n" }
                try? note.write(toFile: "/tmp/la-note-\(rest).txt", atomically: true, encoding: .utf8)
            }
            .environment(\.tracksBodyWeight, preferences.tracksBodyWeight)
            .preferredColorScheme(preferences.appearance.colorScheme)
            .environment(\.locale, preferences.effectiveLocale)
        }
    }
}
