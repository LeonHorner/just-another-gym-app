import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var store: GymStore

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainerFactory.makeContainer(inMemory: false)
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
        _store = State(initialValue: GymStore(modelContainer: container))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .modelContainer(store.modelContainer)
        }
    }
}
