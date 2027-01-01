import Foundation
import GymCore

enum TmpSeed {
    static var mode: String? { ProcessInfo.processInfo.environment["TMP_SHOT"] }
    static var scrollY: Double { Double(ProcessInfo.processInfo.environment["TMP_Y"] ?? "0") ?? 0 }
    @MainActor static func path(_ store: GymStore) -> [StatisticsPage] {
        let bench = store.pinnedVariantIds.first ?? UUID()
        switch mode {
        case "variant": return [.variant(bench)]
        case "all": return [.allExercises]
        case "muscles": return [.muscles(.fourWeeks)]
        default: return []
        }
    }

    @MainActor static func makeStore() throws -> GymStore {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            userDefaults: UserDefaults(suiteName: UUID().uuidString)!)
        func v(_ n: String, _ e: String, _ m: String...) -> Variant {
            let x = store.saveExercise(Exercise(name: n, primaryMuscles: m))
            return store.saveVariant(Variant(exerciseId: x.id, gymAvailability: .allGyms, equipment: e))
        }
        let bench = v("Bankdrücken", "Barbell", "Chest"), ohp = v("Schulterdrücken", "Dumbbell", "Front Delts")
        let tri = v("Trizepsdrücken", "Cable", "Triceps"), row = v("Rudern", "Cable", "Back")
        let curl = v("Bizepscurls", "Dumbbell", "Biceps"), sq = v("Kniebeuge", "Barbell", "Quads")
        let dl = v("Kreuzheben", "Barbell", "Back", "Hamstrings"), fly = v("Butterfly", "Machine", "Chest")
        func d(_ n: String, _ x: [Variant]) -> TrainingDay {
            TrainingDay(name: n, exercises: x.map { PlanExercise(exerciseId: $0.exerciseId, sets: 3, repRange: RepRange(min: 6, max: 10)) })
        }
        let push = d("Push", [bench, ohp, tri, fly]), pull = d("Pull", [row, curl]), legs = d("Beine", [sq])
        func at(_ ago: Int) -> Date { Date().addingTimeInterval(Double(-ago) * 86400 - 600) }
        _ = store.createPlan(name: "PPL", initialVersion: PlanVersion(createdAt: at(100), days: [push, pull, legs]))
        func log(_ day: TrainingDay?, _ ago: Int, _ x: [(Variant, Double, Int)]) {
            store.saveSession(WorkoutSession(
                trainingDayId: day?.id, startedAt: at(ago), durationSeconds: 3600,
                exercises: x.map { item in SessionExercise(variantId: item.0.id, sets: (0..<3).map { _ in WorkoutSet(type: .working, weight: item.1, reps: item.2) }) }))
        }
        for w in 0..<10 {
            let ago = 7 * (9 - w)
            log(pull, ago + 3, [(row, 55 + 2.5 * Double(w / 2), 8 + w % 3), (curl, 12 + Double(w / 4), 10)])
            log(legs, ago + 2, [(sq, 90 + 2.5 * Double(w), 6)])
            log(push, ago + 1, [(bench, 72.5 + 2.5 * Double(w / 3), 7 + w % 3), (ohp, 22, 8), (tri, 20 + 1.25 * Double(w / 2), 10)])
        }
        log(nil, 12, [(dl, 120, 5)])
        log(nil, 26, [(dl, 115, 5)])
        store.saveBodyWeight(BodyWeightEntry(measuredAt: at(30), weight: 79.6))
        store.saveBodyWeight(BodyWeightEntry(measuredAt: at(0), weight: 78.2))
        store.setPinned(true, variantId: bench.id)
        return store
    }
}
