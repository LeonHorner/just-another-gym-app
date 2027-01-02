import Foundation
import SwiftData

/// Adds workouts that are planned on their own (`13.0.0`). All models of `SchemaV12` are unchanged and reused.
enum SchemaV13: VersionedSchema {
    static let versionIdentifier = Schema.Version(13, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV12.models + [
            SDPlannedWorkout.self, SDPlannedWorkoutExercise.self, SDSessionName.self,
        ]
    }

    @Model
    final class SDPlannedWorkout {
        var id: UUID
        var name: String
        /// `yyyy-MM-dd`, so that the day stays the same in every time zone. Nil without a day.
        var day: String?
        var gymId: UUID?
        var note: String?
        var createdAt: Date
        var completedAt: Date?
        var completedSessionId: UUID?

        init(
            id: UUID,
            name: String,
            day: String?,
            gymId: UUID?,
            note: String?,
            createdAt: Date,
            completedAt: Date?,
            completedSessionId: UUID?
        ) {
            self.id = id
            self.name = name
            self.day = day
            self.gymId = gymId
            self.note = note
            self.createdAt = createdAt
            self.completedAt = completedAt
            self.completedSessionId = completedSessionId
        }
    }

    @Model
    final class SDPlannedWorkoutExercise {
        var plannedWorkoutId: UUID
        var orderIndex: Int
        var exerciseId: UUID
        var sets: Int
        var warmUpSets: Int
        var repMin: Int
        var repMax: Int
        var restSeconds: Int?
        var supersetGroup: Int?
        var note: String?

        init(
            plannedWorkoutId: UUID,
            orderIndex: Int,
            exerciseId: UUID,
            sets: Int,
            warmUpSets: Int,
            repMin: Int,
            repMax: Int,
            restSeconds: Int?,
            supersetGroup: Int?,
            note: String?
        ) {
            self.plannedWorkoutId = plannedWorkoutId
            self.orderIndex = orderIndex
            self.exerciseId = exerciseId
            self.sets = sets
            self.warmUpSets = warmUpSets
            self.repMin = repMin
            self.repMax = repMax
            self.restSeconds = restSeconds
            self.supersetGroup = supersetGroup
            self.note = note
        }
    }

    /// Exists only for sessions of planned workouts. References them by id, because a new property would change the
    /// `SchemaV1` models.
    @Model
    final class SDSessionName {
        var sessionId: UUID
        var name: String

        init(sessionId: UUID, name: String) {
            self.sessionId = sessionId
            self.name = name
        }
    }
}
