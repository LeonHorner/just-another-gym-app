import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var store: GymStore
    @State private var preferences = AppPreferences()

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainerFactory.makeContainer(inMemory: false)
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
        let store = GymStore(modelContainer: container)
        let useGerman = AppFormatting.currentLanguageIsGerman()
        store.addStandardExercises(useGerman: useGerman)
        // A new app language applies with the next start, so this is the place to follow it.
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
