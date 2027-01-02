import Foundation
import GymCore

enum TmpSeed {
    static var mode: String? { ProcessInfo.processInfo.environment["TMP_SHOT"] }
    static var scrollY: Double { Double(ProcessInfo.processInfo.environment["TMP_Y"] ?? "0") ?? 0 }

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
        func e(_ x: [Variant]) -> [PlanExercise] { x.map { PlanExercise(exerciseId: $0.exerciseId, sets: 3, repRange: RepRange(min: 8, max: 12)) } }
        func at(_ ago: Int) -> Date { Date().addingTimeInterval(Double(-ago) * 86400 - 600) }
        let gym = store.addGym(name: "FitInn")!
        if mode != "noplan" {
            _ = store.createPlan(name: "PPL", initialVersion: PlanVersion(createdAt: at(100), days: [
                TrainingDay(name: "Push", exercises: e([bench, ohp, tri])), TrainingDay(name: "Pull", exercises: e([row, curl])), TrainingDay(name: "Beine", exercises: e([sq]))]))
        }
        for (ago, n) in [(2, nil), (5, nil), (9, "Ganzkörper Hotel")] as [(Int, String?)] {
            store.saveSession(WorkoutSession(name: n, startedAt: at(ago), durationSeconds: 3000, exercises: [
                SessionExercise(variantId: bench.id, sets: [WorkoutSet(type: .working, weight: 60, reps: 8)])]))
        }
        store.saveBodyWeight(BodyWeightEntry(measuredAt: at(0), weight: 78.2))
        if mode == "emptyplans" { return store }
        func day(_ d: Int) -> CalendarDay { CalendarDay(at(-d), calendar: .current) }
        var hotel = e([bench, row, ohp, curl, sq])
        hotel[0].supersetGroup = 1; hotel[1].supersetGroup = 1; hotel[2].note = "Langsam ablassen"; hotel[0].warmUpSets = 1
        store.savePlannedWorkout(PlannedWorkout(name: "Ganzkörper Hotel", day: day(0), gymId: gym.id, note: "Nur Kurzhanteln bis 20 kg", exercises: hotel, createdAt: at(3)))
        store.savePlannedWorkout(PlannedWorkout(name: "Arme", day: day(3), exercises: e([curl, tri]), createdAt: at(2)))
        store.savePlannedWorkout(PlannedWorkout(name: "Mobilität", exercises: e([sq]), createdAt: at(1)))
        store.savePlannedWorkout(PlannedWorkout(name: "Rücken Extra", day: day(-4), exercises: e([row]), createdAt: at(9)))
        store.savePlannedWorkout(PlannedWorkout(name: "Ganzkörper Hotel", exercises: hotel, createdAt: at(12), completedAt: at(9)))
        return store
    }
}
