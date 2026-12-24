import GymCore
import SwiftData
import SwiftUI

@main
struct JustAnotherGymApp: App {
    @State private var store: GymStore
    @State private var preferences = AppPreferences()

    @State private var check: CompletedWorkout?

    init() {
        if ProcessInfo.processInfo.arguments.contains("-planCheck") {
            let store = GymStore.makePreviewStore(populated: false)
            let ex = ["Bankdrücken", "Seitheben", "Trizepsdrücken", "Schulterdrücken", "Schrägbankdrücken", "Face Pulls"]
                .map { store.saveExercise(Exercise(name: $0)) }
            for e in ex { _ = store.saveVariant(Variant(exerciseId: e.id, equipment: "Dumbbell", weightStep: 2.5)) }
            let day = TrainingDay(name: "Push", exercises: ex.prefix(4).map { PlanExercise(exerciseId: $0.id, sets: 3, repRange: .hypertrophy) })
            let version = PlanVersion(createdAt: store.now().addingTimeInterval(-86_400), days: [day])
            _ = store.createPlan(name: "Plan", initialVersion: version)
            let vm = ActiveWorkoutViewModel.startPlanDay(day: day, planVersionId: version.id, gymId: nil, store: store)
            vm.substituteExercise(at: 0, with: ex[4].id, store: store)
            vm.addWorkingSet(exerciseIndex: 1)
            vm.removeExercise(at: 2)
            vm.addExercise(exerciseId: ex[5].id, store: store)
            vm.moveExercise(from: 2, to: 1)
            vm.linkSuperset(indexA: 2, indexB: 3)
            for i in vm.exercises.indices {
                for s in vm.exercises[i].sets.indices {
                    vm.updateSet(exerciseIndex: i, setIndex: s, weight: 20, reps: 10, rir: nil, confirmCheckOff: true, store: store)
                }
            }
            if let session = vm.saveSession(to: store) {
                _check = State(initialValue: CompletedWorkout(session: session, title: vm.title, store: store, layout: vm.workoutLayout()))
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
            Group { if let check { WorkoutCompleteView(workout: check, onDone: {}) } else { RootTabView() } }
                .dismissesKeyboardOnOutsideTap()
                .environment(store)
                .environment(preferences)
                .preferredColorScheme(preferences.appearance.colorScheme)
                .environment(\.locale, preferences.effectiveLocale)
                .modelContainer(store.modelContainer)
        }
    }
}
