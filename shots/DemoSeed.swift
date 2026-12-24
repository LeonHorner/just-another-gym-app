import Foundation
import GymCore
import SwiftData

/// Temporary: synthetic data for README screenshots. Never merged.
@MainActor
enum DemoSeed {
    static let screen = ProcessInfo.processInfo.environment["DEMO_SCREEN"] ?? "home"
    nonisolated static var tab: AppTab {
        switch ProcessInfo.processInfo.environment["DEMO_SCREEN"] {
        case "plans": .plans
        case "statistics": .statistics
        case "exercises": .exercises
        default: .training
        }
    }

    static func makeStore() -> GymStore {
        let container = try! ModelContainerFactory.makeContainer(inMemory: true)
        let defaults = UserDefaults(suiteName: "demo")!
        defaults.removePersistentDomain(forName: "demo")
        let store = GymStore(modelContainer: container, userDefaults: defaults)
        store.addStandardExercises(useGerman: false)
        store.markNotificationPermissionRequested()
        let gym = store.addGym(name: "City Gym")!
        _ = store.addGym(name: "Hotel Gym", selectAsCurrent: false)
        func ex(_ name: String) -> Exercise {
            guard let e = store.snapshot.exercises.first(where: { $0.name == name }) else { fatalError("missing \(name)") }
            return e
        }
        typealias Item = (name: String, sets: Int, start: Double, step: Double, rest: Int, superset: Int?)
        let split: [(String, [Item])] = [
            ("Push", [("Bench Press", 3, 60, 2.5, 150, nil), ("Incline Bench Press", 3, 45, 2.5, 120, nil), ("Lateral Raise", 3, 7.5, 1.25, 60, 1), ("Triceps Pushdown", 3, 20, 2.5, 60, 1)]),
            ("Legs", [("Squat", 3, 80, 2.5, 180, nil), ("Leg Press", 3, 140, 5, 150, nil), ("Leg Extension", 3, 40, 2.5, 90, 1), ("Seated Leg Curl", 3, 35, 2.5, 90, 1)]),
            ("Pull", [("Lat Pulldown", 3, 55, 2.5, 120, nil), ("Seated Row", 3, 50, 2.5, 120, nil), ("Biceps Curl", 3, 20, 2.5, 60, nil)]),
        ]
        let now = Date()
        let days = split.map { day in
            TrainingDay(name: day.0, exercises: day.1.map {
                PlanExercise(exerciseId: ex($0.name).id, sets: $0.sets, repRange: .hypertrophy, restSeconds: $0.rest, supersetGroup: $0.superset)
            })
        }
        let version = PlanVersion(createdAt: now.addingTimeInterval(-80 * 86_400), reason: "Initial plan", days: days)
        var sessions: [WorkoutSession] = []
        let count = 34
        for index in 0..<count {
            let dayIndex = index % 3
            let round = index / 3
            let start = now.addingTimeInterval(-Double(count - index) * 2.25 * 86_400 + 1.0 * 86_400)
            let exercises = split[dayIndex].1.enumerated().map { offset, item in
                // Reps climb over three rounds, then the weight goes up one step.
                let phase = (round + offset + 1) % 3
                let weight = item.start + Double((round + offset + 1) / 3) * item.step
                let reps = [[10, 9, 8], [11, 10, 10], [12, 12, 12]][phase]
                let variant = store.snapshot.variants.first { $0.exerciseId == ex(item.name).id }!
                return SessionExercise(variantId: variant.id, supersetGroup: item.superset, sets: reps.map { WorkoutSet(type: .working, weight: weight, reps: $0) })
            }
            sessions.append(WorkoutSession(
                planVersionId: version.id, trainingDayId: days[dayIndex].id, gymId: gym.id,
                startedAt: start, durationSeconds: 3000 + (index * 137) % 900, exercises: exercises))
        }
        let plan = Plan(name: "Push / Legs / Pull", versions: [version])
        store.mergeImportedSnapshot(GymDataSnapshot(weightUnit: .kg, plans: [plan], sessions: sessions))
        store.setActivePlan(plan.id)
        store.setLastSelectedGym(gym.id)
        return store
    }
}
