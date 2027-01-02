import Foundation
import GymCore
import SwiftData

/// Planned workouts and the names of their sessions. The caller of every writing function saves.
extension GymCoreMapper {
    static func loadPlannedWorkouts(from context: ModelContext) throws -> [PlannedWorkout] {
        let exercises = Dictionary(
            grouping: try context.fetch(
                FetchDescriptor<SchemaV13.SDPlannedWorkoutExercise>(
                    sortBy: [SortDescriptor(\.orderIndex)]
                )
            ),
            by: \.plannedWorkoutId
        )
        return try context.fetch(
            FetchDescriptor<SchemaV13.SDPlannedWorkout>(sortBy: [SortDescriptor(\.createdAt)])
        )
        .map { model in
            PlannedWorkout(
                id: model.id,
                name: model.name,
                day: model.day.flatMap { CalendarDay($0) },
                gymId: model.gymId,
                note: model.note,
                exercises: (exercises[model.id] ?? []).map {
                    PlanExercise(
                        exerciseId: $0.exerciseId,
                        sets: $0.sets,
                        repRange: RepRange(min: $0.repMin, max: $0.repMax),
                        restSeconds: $0.restSeconds,
                        supersetGroup: $0.supersetGroup,
                        note: $0.note,
                        warmUpSets: $0.warmUpSets
                    )
                },
                createdAt: model.createdAt,
                completedAt: model.completedAt,
                completedSessionId: model.completedSessionId
            )
        }
    }

    /// Adds the workout or replaces the one with the same id.
    static func savePlannedWorkout(_ workout: PlannedWorkout, in context: ModelContext) throws {
        try deletePlannedWorkouts([workout.id], from: context)
        context.insert(
            SchemaV13.SDPlannedWorkout(
                id: workout.id,
                name: workout.name,
                day: workout.day?.text,
                gymId: workout.gymId,
                note: workout.note,
                createdAt: workout.createdAt,
                completedAt: workout.completedAt,
                completedSessionId: workout.completedSessionId
            )
        )
        for (index, exercise) in workout.exercises.enumerated() {
            context.insert(
                SchemaV13.SDPlannedWorkoutExercise(
                    plannedWorkoutId: workout.id,
                    orderIndex: index,
                    exerciseId: exercise.exerciseId,
                    sets: exercise.sets,
                    warmUpSets: exercise.warmUpSets,
                    repMin: exercise.repRange.min,
                    repMax: exercise.repRange.max,
                    restSeconds: exercise.restSeconds,
                    supersetGroup: exercise.supersetGroup,
                    note: exercise.note
                )
            )
        }
    }

    static func deletePlannedWorkouts(_ ids: Set<UUID>, from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkout>())
        where ids.contains(model.id) {
            context.delete(model)
        }
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkoutExercise>())
        where ids.contains(model.plannedWorkoutId) {
            context.delete(model)
        }
    }

    static func deleteAllPlannedWorkouts(from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkout>()) {
            context.delete(model)
        }
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkoutExercise>()) {
            context.delete(model)
        }
    }

    /// Planned workouts of a deleted gym take the gym that is selected at the start.
    static func removeGym(_ gymId: UUID, fromPlannedWorkoutsIn context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkout>())
        where model.gymId == gymId {
            model.gymId = nil
        }
    }

    // MARK: - Sessions

    static func sessionNames(from context: ModelContext) throws -> [UUID: String] {
        Dictionary(
            try context.fetch(FetchDescriptor<SchemaV13.SDSessionName>()).map {
                ($0.sessionId, $0.name)
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// Stores the name of the session, or removes it without one.
    static func saveName(of session: WorkoutSession, in context: ModelContext) throws {
        try deleteSessionName(session.id, from: context)
        if let name = session.name {
            context.insert(SchemaV13.SDSessionName(sessionId: session.id, name: name))
        }
    }

    static func deleteSessionName(_ sessionId: UUID, from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDSessionName>())
        where model.sessionId == sessionId {
            context.delete(model)
        }
    }

    static func deleteAllSessionNames(from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV13.SDSessionName>()) {
            context.delete(model)
        }
    }
}
