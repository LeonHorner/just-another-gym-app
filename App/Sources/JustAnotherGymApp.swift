import GymCore
import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var store: GymStore
    @State private var preferences = AppPreferences()
    @State private var health: HealthSync
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if ProcessInfo.processInfo.arguments.contains("-uiCheck") {
            let store = GymStore.makePreviewStore()
            if !ProcessInfo.processInfo.arguments.contains("-noWeights") {
                for (index, weight) in [79.6, 79.2, 79.4, 78.9, 78.8, 79.0, 78.5, 78.3, 78.5, 78.1, 78.0, 78.2].enumerated() {
                    store.saveBodyWeight(
                        BodyWeightEntry(measuredAt: store.now().addingTimeInterval(Double(index - 11) * 7 * 86_400), weight: weight))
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
        _health = State(initialValue: HealthSync(store: store))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .dismissesKeyboardOnOutsideTap()
                .environment(store)
                .environment(preferences)
                .environment(health)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { health.sync() }
                }
                .preferredColorScheme(preferences.appearance.colorScheme)
                .environment(\.locale, preferences.effectiveLocale)
                .modelContainer(store.modelContainer)
        }
    }
}
