import GymCore
import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var store: GymStore
    @State private var preferences = AppPreferences()

    init() {
        if ProcessInfo.processInfo.arguments.contains("-calendarCheck") {
            let store = GymStore.makePreviewStore()
            var sample = store.snapshot.sessions[0]
            let base = sample.startedAt
            for (daysBack, count) in [(2, 2), (3, 4)] {
                for index in 0..<count {
                    sample = WorkoutSession(
                        planVersionId: sample.planVersionId, trainingDayId: sample.trainingDayId, gymId: sample.gymId,
                        startedAt: base.addingTimeInterval(Double(-daysBack * 86_400 + index * 3600)),
                        durationSeconds: 1800 + index * 60, exercises: sample.exercises)
                    store.saveSession(sample)
                }
            }
            _store = State(initialValue: store)
            return
        }
        let container: ModelContainer
        do {
            container = try ModelContainerFactory.makeContainer(inMemory: false)
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
        let store = GymStore(modelContainer: container)
        let useGerman = AppFormatting.currentLanguageIsGerman()
        store.addStandardExercises(useGerman: useGerman)
        // Follows a change of the iPhone language, which restarts the app.
        store.localizeStandardExercises(useGerman: useGerman)
        _store = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .dismissesKeyboardOnOutsideTap()
                .environment(store)
                .environment(preferences)
                .preferredColorScheme(preferences.appearance.colorScheme)
                .environment(\.locale, preferences.effectiveLocale)
                .modelContainer(store.modelContainer)
        }
    }
}
