import Foundation
import SwiftData

/// Initial released SwiftData schema (`1.0.0`).
///
/// Ordered child relationships (`versions`, `days`, `exercises`, `sets`) store an explicit
/// `orderIndex` because SwiftData relationship arrays do not guarantee ordering.
/// Never modify a released schema version; introduce `SchemaV2` with a migration stage instead.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            SDGym.self,
            SDExercise.self,
            SDVariant.self,
            SDPlan.self,
            SDPlanVersion.self,
            SDTrainingDay.self,
            SDPlanExercise.self,
            SDSession.self,
            SDSessionExercise.self,
            SDWorkoutSet.self,
            SDAppSettings.self,
        ]
    }

    @Model
    final class SDGym {
        var id: UUID
        var name: String
        var createdAt: Date

        init(id: UUID = UUID(), name: String, createdAt: Date = Date(timeIntervalSince1970: 0)) {
            self.id = id
            self.name = name
            self.createdAt = createdAt
        }
    }

    @Model
    final class SDExercise {
        var id: UUID
        var name: String
        var primaryMuscles: [String]
        var secondaryMuscles: [String]
        var exerciseDescription: String

        init(
            id: UUID = UUID(),
            name: String,
            primaryMuscles: [String] = [],
            secondaryMuscles: [String] = [],
            exerciseDescription: String = ""
        ) {
            self.id = id
            self.name = name
            self.primaryMuscles = primaryMuscles
            self.secondaryMuscles = secondaryMuscles
            self.exerciseDescription = exerciseDescription
        }
    }

    @Model
    final class SDVariant {
        var id: UUID
        var exerciseId: UUID
        var gymAvailabilityRaw: String
        var gymIds: [UUID]
        var equipment: String
        var weightKindRaw: String
        var weightStep: Double?
        var baseWeight: Double?
        var availableWeights: [Double]?
        var settings: String
        var externalVideoURLString: String?
        var localMediaFilenames: [String]

        init(
            id: UUID = UUID(),
            exerciseId: UUID,
            gymAvailabilityRaw: String,
            gymIds: [UUID] = [],
            equipment: String,
            weightKindRaw: String,
            weightStep: Double? = nil,
            baseWeight: Double? = nil,
            availableWeights: [Double]? = nil,
            settings: String = "",
            externalVideoURLString: String? = nil,
            localMediaFilenames: [String] = []
        ) {
            self.id = id
            self.exerciseId = exerciseId
            self.gymAvailabilityRaw = gymAvailabilityRaw
            self.gymIds = gymIds
            self.equipment = equipment
            self.weightKindRaw = weightKindRaw
            self.weightStep = weightStep
            self.baseWeight = baseWeight
            self.availableWeights = availableWeights
            self.settings = settings
            self.externalVideoURLString = externalVideoURLString
            self.localMediaFilenames = localMediaFilenames
        }
    }

    @Model
    final class SDPlan {
        var id: UUID
        var name: String
        @Relationship(deleteRule: .cascade, inverse: \SDPlanVersion.plan)
        var versions: [SDPlanVersion]

        init(id: UUID = UUID(), name: String, versions: [SDPlanVersion] = []) {
            self.id = id
            self.name = name
            self.versions = versions
        }
    }

    @Model
    final class SDPlanVersion {
        var id: UUID
        var orderIndex: Int
        var createdAt: Date
        var reason: String?
        var plan: SDPlan?
        @Relationship(deleteRule: .cascade, inverse: \SDTrainingDay.planVersion)
        var days: [SDTrainingDay]

        init(
            id: UUID = UUID(),
            orderIndex: Int,
            createdAt: Date,
            reason: String? = nil,
            days: [SDTrainingDay] = []
        ) {
            self.id = id
            self.orderIndex = orderIndex
            self.createdAt = createdAt
            self.reason = reason
            self.days = days
        }
    }

    @Model
    final class SDTrainingDay {
        var id: UUID
        var orderIndex: Int
        var name: String
        var planVersion: SDPlanVersion?
        @Relationship(deleteRule: .cascade, inverse: \SDPlanExercise.trainingDay)
        var exercises: [SDPlanExercise]

        init(
            id: UUID = UUID(),
            orderIndex: Int,
            name: String,
            exercises: [SDPlanExercise] = []
        ) {
            self.id = id
            self.orderIndex = orderIndex
            self.name = name
            self.exercises = exercises
        }
    }

    @Model
    final class SDPlanExercise {
        var id: UUID
        var orderIndex: Int
        var exerciseId: UUID
        var sets: Int
        var repMin: Int
        var repMax: Int
        var restSeconds: Int?
        var supersetGroup: Int?
        var note: String?
        var trainingDay: SDTrainingDay?

        init(
            id: UUID = UUID(),
            orderIndex: Int,
            exerciseId: UUID,
            sets: Int,
            repMin: Int,
            repMax: Int,
            restSeconds: Int? = nil,
            supersetGroup: Int? = nil,
            note: String? = nil
        ) {
            self.id = id
            self.orderIndex = orderIndex
            self.exerciseId = exerciseId
            self.sets = sets
            self.repMin = repMin
            self.repMax = repMax
            self.restSeconds = restSeconds
            self.supersetGroup = supersetGroup
            self.note = note
        }
    }

    @Model
    final class SDSession {
        var id: UUID
        var planVersionId: UUID?
        var trainingDayId: UUID?
        var gymId: UUID?
        var startedAt: Date
        var durationSeconds: Int?
        @Relationship(deleteRule: .cascade, inverse: \SDSessionExercise.session)
        var exercises: [SDSessionExercise]

        init(
            id: UUID = UUID(),
            planVersionId: UUID? = nil,
            trainingDayId: UUID? = nil,
            gymId: UUID? = nil,
            startedAt: Date,
            durationSeconds: Int? = nil,
            exercises: [SDSessionExercise] = []
        ) {
            self.id = id
            self.planVersionId = planVersionId
            self.trainingDayId = trainingDayId
            self.gymId = gymId
            self.startedAt = startedAt
            self.durationSeconds = durationSeconds
            self.exercises = exercises
        }
    }

    @Model
    final class SDSessionExercise {
        var id: UUID
        var orderIndex: Int
        var variantId: UUID
        var supersetGroup: Int?
        var note: String?
        var session: SDSession?
        @Relationship(deleteRule: .cascade, inverse: \SDWorkoutSet.sessionExercise)
        var sets: [SDWorkoutSet]

        init(
            id: UUID = UUID(),
            orderIndex: Int,
            variantId: UUID,
            supersetGroup: Int? = nil,
            note: String? = nil,
            sets: [SDWorkoutSet] = []
        ) {
            self.id = id
            self.orderIndex = orderIndex
            self.variantId = variantId
            self.supersetGroup = supersetGroup
            self.note = note
            self.sets = sets
        }
    }

    @Model
    final class SDWorkoutSet {
        var id: UUID
        var orderIndex: Int
        var typeRaw: String
        var weight: Double?
        var reps: Int?
        var distanceMeters: Double?
        var durationSeconds: Int?
        var rir: Int?
        var sessionExercise: SDSessionExercise?

        init(
            id: UUID = UUID(),
            orderIndex: Int,
            typeRaw: String,
            weight: Double? = nil,
            reps: Int? = nil,
            distanceMeters: Double? = nil,
            durationSeconds: Int? = nil,
            rir: Int? = nil
        ) {
            self.id = id
            self.orderIndex = orderIndex
            self.typeRaw = typeRaw
            self.weight = weight
            self.reps = reps
            self.distanceMeters = distanceMeters
            self.durationSeconds = durationSeconds
            self.rir = rir
        }
    }

    @Model
    final class SDAppSettings {
        var id: UUID
        var weightUnitRaw: String
        var showRIRColumn: Bool
        var lastSelectedGymId: UUID?
        var activePlanId: UUID?
        var hasRequestedNotificationPermission: Bool

        init(
            id: UUID = UUID(),
            weightUnitRaw: String = "kg",
            showRIRColumn: Bool = false,
            lastSelectedGymId: UUID? = nil,
            activePlanId: UUID? = nil,
            hasRequestedNotificationPermission: Bool = false
        ) {
            self.id = id
            self.weightUnitRaw = weightUnitRaw
            self.showRIRColumn = showRIRColumn
            self.lastSelectedGymId = lastSelectedGymId
            self.activePlanId = activePlanId
            self.hasRequestedNotificationPermission = hasRequestedNotificationPermission
        }
    }
}
