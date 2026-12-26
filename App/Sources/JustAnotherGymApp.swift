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
                guard let kind = ProcessInfo.processInfo.environment["TMP_LA"] else { return }
                for a in Activity<RestTimerAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
                let state = RestTimerAttributes.ContentState(exerciseName: "Beinpresse", variantName: "Maschine", setLabel: "Aufwärmsatz", targetSummary: "60 kg × 8", suggestionSummary: nil, completedSets: 0, totalSets: 15, canCheckOff: true, phase: .ready, endDate: Date(), totalSeconds: 1, languageCode: "de")
                try? await Task.sleep(for: .seconds(1))
                var note = "enabled \(ActivityAuthorizationInfo().areActivitiesEnabled) "
                do { let a = try Activity.request(attributes: RestTimerAttributes(sessionId: kind), content: ActivityContent(state: state, staleDate: nil), pushType: nil); note += "ok \(a.id)" } catch { note += "\(error)" }
                try? await Task.sleep(for: .seconds(1))
                note += " count \(Activity<RestTimerAttributes>.activities.map { "\($0.activityState)" })"
                try? note.write(toFile: "/tmp/note-\(kind).txt", atomically: true, encoding: .utf8)
            }
            .environment(\.tracksBodyWeight, preferences.tracksBodyWeight)
            .preferredColorScheme(preferences.appearance.colorScheme)
            .environment(\.locale, preferences.effectiveLocale)
        }
    }
}
