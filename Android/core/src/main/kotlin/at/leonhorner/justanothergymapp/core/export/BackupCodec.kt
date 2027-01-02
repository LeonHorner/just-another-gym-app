@file:UseSerializers(InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.core.export

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.InstantIso8601Serializer
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.StandardExerciseCatalog
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.convertedToKilograms
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive

/** Errors raised when decoding or validating a versioned JSON backup file. */
sealed class BackupException(message: String) : Exception(message) {
    class InvalidJson(detail: String) : BackupException("Invalid JSON: $detail")

    class UnsupportedVersion(val version: Int) :
        BackupException("Unsupported backup formatVersion: $version")

    data object MissingFormatVersion : BackupException("Missing required field 'formatVersion'.")
}

/** Top-level payload defined by `spec/export.schema.json` (`formatVersion: 1`). */
@Serializable
data class BackupDocument(
    val formatVersion: Int = ExportFormat.CURRENT_VERSION,
    val exportedAt: Instant,
    /**
     * Unit of all weights in the document. Exports use kilograms; [BackupCodec.decode] converts
     * older ones.
     */
    val weightUnit: WeightUnit,
    /** The user's default unit, or `null` in older exports, where it is [weightUnit]. */
    val defaultWeightUnit: WeightUnit? = null,
    val gyms: List<Gym> = emptyList(),
    val exercises: List<Exercise> = emptyList(),
    val variants: List<Variant> = emptyList(),
    val plans: List<Plan> = emptyList(),
    val sessions: List<WorkoutSession> = emptyList(),
    val bodyWeights: List<BodyWeightEntry> = emptyList(),
    val plannedWorkouts: List<PlannedWorkout> = emptyList(),
) {
    /** Converts this document into a [GymDataSnapshot]. */
    val snapshot: GymDataSnapshot
        get() =
            GymDataSnapshot(
                weightUnit = defaultWeightUnit ?: weightUnit,
                gyms = gyms,
                exercises = exercises,
                variants = variants.map { it.normalized() },
                plans = plans,
                sessions = sessions,
                bodyWeights = bodyWeights,
                plannedWorkouts = plannedWorkouts,
            )

    /**
     * The same document with the first entry of every id, see
     * [GymDataSnapshot.keepingFirstEntryOfEachId].
     */
    internal fun keepingFirstEntryOfEachId(): BackupDocument =
        copy(
            gyms = gyms.distinctBy { it.id },
            exercises = exercises.distinctBy { it.id },
            variants = variants.distinctBy { it.id },
            plans = plans.distinctBy { it.id },
            sessions = sessions.distinctBy { it.id },
            bodyWeights = bodyWeights.distinctBy { it.id },
            plannedWorkouts = plannedWorkouts.distinctBy { it.id },
        )

    /** The same document with all weights in kilograms. */
    internal fun convertedToKilograms(): BackupDocument {
        if (weightUnit == WeightUnit.kg) return this
        val converted = snapshot.convertedToKilograms(weightUnit)
        return copy(
            weightUnit = WeightUnit.kg,
            defaultWeightUnit = converted.weightUnit,
            gyms = converted.gyms,
            variants = converted.variants,
            sessions = converted.sessions,
            bodyWeights = converted.bodyWeights,
        )
    }
}

/** Pure preview describing what importing a backup would add versus skip by UUID. */
data class BackupMergePreview(
    val document: BackupDocument,
    val addedGyms: List<Gym>,
    val skippedGymCount: Int,
    val addedExercises: List<Exercise>,
    val skippedExerciseCount: Int,
    val addedVariants: List<Variant>,
    val skippedVariantCount: Int,
    val addedPlans: List<Plan>,
    val skippedPlanCount: Int,
    val addedSessions: List<WorkoutSession>,
    val skippedSessionCount: Int,
    val addedBodyWeights: List<BodyWeightEntry>,
    val skippedBodyWeightCount: Int,
    val addedPlannedWorkouts: List<PlannedWorkout>,
    val skippedPlannedWorkoutCount: Int,
) {
    val totalAdditions: Int
        get() =
            addedGyms.size +
                addedExercises.size +
                addedVariants.size +
                addedPlans.size +
                addedSessions.size +
                addedBodyWeights.size +
                addedPlannedWorkouts.size
}

/** Encodes, decodes, validates, and previews UUID-based merges for versioned JSON backups. */
object BackupCodec {
    private val prettyJson = Json {
        prettyPrint = true
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
    }

    private val compactJson = Json {
        prettyPrint = false
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
    }

    /** Encodes a [GymDataSnapshot] as UTF-8 JSON matching `spec/export.schema.json`. */
    fun export(
        snapshot: GymDataSnapshot,
        exportedAt: Instant,
        prettyPrinted: Boolean = true,
    ): String {
        val document =
            BackupDocument(
                formatVersion = ExportFormat.CURRENT_VERSION,
                exportedAt = exportedAt,
                weightUnit = WeightUnit.kg,
                defaultWeightUnit = snapshot.weightUnit,
                gyms = snapshot.gyms,
                exercises = snapshot.exercises,
                variants = snapshot.variants.map { it.normalized() },
                plans = snapshot.plans,
                sessions = snapshot.sessions,
                bodyWeights = snapshot.bodyWeights,
                plannedWorkouts = snapshot.plannedWorkouts,
            )
        return encode(document, prettyPrinted)
    }

    /** Encodes a [BackupDocument] with UTC ISO-8601 dates. */
    fun encode(document: BackupDocument, prettyPrinted: Boolean = true): String {
        val formatter = if (prettyPrinted) prettyJson else compactJson
        return formatter.encodeToString(BackupDocument.serializer(), document)
    }

    /**
     * Decodes and validates a backup payload with all weights in kilograms. Unknown properties are
     * ignored by design, and an id that occurs more than once keeps its first entry.
     */
    fun decode(rawJson: String): BackupDocument {
        val element =
            try {
                compactJson.parseToJsonElement(rawJson)
            } catch (e: Exception) {
                throw BackupException.InvalidJson(e.message ?: "Malformed JSON")
            }

        val obj =
            element as? JsonObject
                ?: throw BackupException.InvalidJson("Top-level JSON value must be an object.")

        val versionElement = obj["formatVersion"] ?: throw BackupException.MissingFormatVersion
        val version =
            try {
                val primitive = versionElement.jsonPrimitive
                if (primitive.isString)
                    throw BackupException.InvalidJson("formatVersion must be an integer.")
                primitive.intOrNull
                    ?: throw BackupException.InvalidJson("formatVersion must be an integer.")
            } catch (e: BackupException) {
                throw e
            } catch (_: Exception) {
                throw BackupException.InvalidJson("formatVersion must be an integer.")
            }

        if (version != ExportFormat.CURRENT_VERSION) {
            throw BackupException.UnsupportedVersion(version)
        }

        return try {
            compactJson
                .decodeFromString(BackupDocument.serializer(), rawJson)
                .keepingFirstEntryOfEachId()
                .convertedToKilograms()
        } catch (e: Exception) {
            throw BackupException.InvalidJson(e.message ?: "Failed to decode BackupDocument")
        }
    }

    /**
     * Parses [rawJson] and builds a pure preview comparing incoming UUIDs against [existing].
     * Objects are matched strictly by `id` (UUID), never by name. Untouched standard exercises that
     * [standardExercises] replaces with the version in the backup count as added.
     */
    fun previewImport(
        rawJson: String,
        current: GymDataSnapshot,
        standardExercises: StandardExerciseCatalog? = null,
        keepingVariantIds: Set<UUID> = emptySet(),
    ): BackupMergePreview {
        val document = decode(rawJson)
        val existing =
            standardExercises?.importBase(current, document.snapshot, keepingVariantIds) ?: current

        val existingGymIds = existing.gyms.map { it.id }.toSet()
        val existingExerciseIds = existing.exercises.map { it.id }.toSet()
        val existingVariantIds = existing.variants.map { it.id }.toSet()
        val existingPlanIds = existing.plans.map { it.id }.toSet()
        val existingSessionIds = existing.sessions.map { it.id }.toSet()
        val existingBodyWeightIds = existing.bodyWeights.map { it.id }.toSet()

        val addedGyms = document.gyms.filter { it.id !in existingGymIds }
        val addedExercises = document.exercises.filter { it.id !in existingExerciseIds }
        val addedVariants =
            document.variants.filter { it.id !in existingVariantIds }.map { it.normalized() }
        val addedPlans = document.plans.filter { it.id !in existingPlanIds }
        val addedSessions = document.sessions.filter { it.id !in existingSessionIds }
        val addedBodyWeights = document.bodyWeights.filter { it.id !in existingBodyWeightIds }

        val existingPlannedWorkoutIds = existing.plannedWorkouts.map { it.id }.toSet()
        val addedPlannedWorkouts =
            document.plannedWorkouts.filter { it.id !in existingPlannedWorkoutIds }

        return BackupMergePreview(
            document = document,
            addedGyms = addedGyms,
            skippedGymCount = document.gyms.size - addedGyms.size,
            addedExercises = addedExercises,
            skippedExerciseCount = document.exercises.size - addedExercises.size,
            addedVariants = addedVariants,
            skippedVariantCount = document.variants.size - addedVariants.size,
            addedPlans = addedPlans,
            skippedPlanCount = document.plans.size - addedPlans.size,
            addedSessions = addedSessions,
            skippedSessionCount = document.sessions.size - addedSessions.size,
            addedBodyWeights = addedBodyWeights,
            skippedBodyWeightCount = document.bodyWeights.size - addedBodyWeights.size,
            addedPlannedWorkouts = addedPlannedWorkouts,
            skippedPlannedWorkoutCount = document.plannedWorkouts.size - addedPlannedWorkouts.size,
        )
    }
}
