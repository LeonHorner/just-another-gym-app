import GymCore
import HealthKit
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
            UserDefaults.standard.removeObject(forKey: AppPreferences.bodyWeightKey)
            UserDefaults.standard.removeObject(forKey: HealthSync.featuresKey)
            UserDefaults.standard.removeObject(forKey: HealthSync.outboxKey)
            _health = State(initialValue: HealthSync(store: store))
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

    @State private var checkResult = "running"

    /// Temporary check with the real Apple Health of the simulator.
    private func runHealthCheck() async {
        var lines: [String] = []
        let hk = HKHealthStore()
        func dump(_ label: String) async {
            let workouts = (try? await HKSampleQueryDescriptor(predicates: [.workout()], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: hk)) ?? []
            let energy = (try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.activeEnergyBurned))], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: hk)) ?? []
            let weights = (try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass))], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: hk)) ?? []
            lines.append("\(label): workouts \(workouts.map { "\(Int($0.duration))s \($0.workoutActivityType.rawValue) \($0.metadata?[HKMetadataKeyWorkoutBrandName] ?? "-")" }) energy \(energy.map { $0.quantity.doubleValue(for: .kilocalorie()) }) weights \(weights.map { $0.quantity.doubleValue(for: .gramUnit(with: .kilo)) }) entries \(store.snapshot.bodyWeights.count) problem \(String(describing: health.problem)) on \(health.enabled.map(\.rawValue).sorted())")
            checkResult = "running " + lines.joined(separator: " | ")
        }
        // Lets the test query everything the app wrote.
        await health.turnOn(.workouts)
        await dump("on")
        try? await Task.sleep(for: .seconds(4))
        await health.turnOn(.calories)
        await dump("calories")
        try? await Task.sleep(for: .seconds(4))
        await health.turnOn(.writeBodyWeight)
        await dump("writeBodyWeight")
        try? await Task.sleep(for: .seconds(4))
        await health.turnOn(.readBodyWeight)
        await dump("readBodyWeight")
        var session = WorkoutSession(startedAt: Date().addingTimeInterval(-7200), durationSeconds: 3600)
        store.saveSession(session)
        await health.sync().value
        await dump("saved")
        session.durationSeconds = 1800
        store.saveSession(session)
        await health.sync().value
        await dump("changed")
        var entry = BodyWeightEntry(measuredAt: Date(), weight: 81)
        store.saveBodyWeight(entry)
        await health.sync().value
        entry.weight = 82
        store.saveBodyWeight(entry)
        await health.sync().value
        await dump("weight")
        store.deleteSession(id: session.id)
        store.deleteBodyWeight(id: entry.id)
        await health.sync().value
        await dump("deleted")
        checkResult = "finished " + lines.joined(separator: " | ")
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .dismissesKeyboardOnOutsideTap()
                .environment(store)
                .environment(preferences)
                .environment(health)
                .environment(\.tracksBodyWeight, preferences.tracksBodyWeight)
                .overlay {
                    if ProcessInfo.processInfo.arguments.contains("-healthCheck") {
                        Text(checkResult).font(.caption2).accessibilityIdentifier("checkResult")
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
                            .contentShape(Rectangle()).onTapGesture {}
                    }
                }
                .task {
                    if ProcessInfo.processInfo.arguments.contains("-healthCheck") { await runHealthCheck() }
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { health.sync() }
                }
                .preferredColorScheme(preferences.appearance.colorScheme)
                .environment(\.locale, preferences.effectiveLocale)
                .modelContainer(store.modelContainer)
        }
    }
}
