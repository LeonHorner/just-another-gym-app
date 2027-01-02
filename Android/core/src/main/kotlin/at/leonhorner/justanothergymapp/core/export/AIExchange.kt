package at.leonhorner.justanothergymapp.core.export

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.restSecondsOf
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive

/** A single exercise entry inside an AI-proposed training day. */
@Serializable
data class AIPlanProposalExercise(
    val exerciseName: String,
    val sets: Int,
    val repMin: Int,
    val repMax: Int,
    val restSeconds: Int? = null,
    val supersetGroup: Int? = null,
    val note: String? = null,
    val reason: String,
)

/** A named training day inside an AI-proposed training plan. */
@Serializable
data class AIPlanProposalDay(
    val name: String,
    val exercises: List<AIPlanProposalExercise>,
)

/** Versioned proposal payload matching `spec/ai-plan-proposal.schema.json`. */
@Serializable
data class AIPlanProposal(
    val formatVersion: Int = CURRENT_FORMAT_VERSION,
    val summary: String,
    val days: List<AIPlanProposalDay>,
) {
    companion object {
        const val CURRENT_FORMAT_VERSION: Int = 1
    }
}

/** Structured validation errors raised when a pasted AI plan proposal cannot be accepted. */
sealed class AIPlanProposalException(message: String) : Exception(message) {
    class InvalidJson(detail: String) : AIPlanProposalException("Invalid JSON: $detail")

    data object MissingFormatVersion :
        AIPlanProposalException("Missing required field 'formatVersion'.")

    class UnsupportedFormatVersion(val version: Int) :
        AIPlanProposalException(
            "Unsupported proposal formatVersion $version. Expected ${AIPlanProposal.CURRENT_FORMAT_VERSION}."
        )

    data object EmptySummary : AIPlanProposalException("Proposal summary must not be empty.")

    data object EmptyDays :
        AIPlanProposalException("Proposal must contain at least one training day.")

    class EmptyDayName(val dayIndex: Int) :
        AIPlanProposalException("Day ${dayIndex + 1} must have a non-empty name.")

    class EmptyExerciseName(val dayName: String, val exerciseIndex: Int) :
        AIPlanProposalException(
            "Exercise ${exerciseIndex + 1} in '$dayName' must have a non-empty name."
        )

    class InvalidSetCount(val dayName: String, val exerciseName: String, val sets: Int) :
        AIPlanProposalException(
            "'$exerciseName' in '$dayName' has invalid set count ($sets). Must be at least 1."
        )

    class InvalidRepRange(
        val dayName: String,
        val exerciseName: String,
        val repMin: Int,
        val repMax: Int,
    ) :
        AIPlanProposalException(
            "'$exerciseName' in '$dayName' has invalid rep range ($repMin-$repMax)."
        )

    class InvalidRestSeconds(val dayName: String, val exerciseName: String, val restSeconds: Int) :
        AIPlanProposalException(
            "'$exerciseName' in '$dayName' has invalid rest duration ($restSeconds s)."
        )

    class InvalidSupersetGroup(val dayName: String, val exerciseName: String, val group: Int) :
        AIPlanProposalException(
            "'$exerciseName' in '$dayName' has invalid superset group ($group). Must be at least 1."
        )

    class MissingReason(val dayName: String, val exerciseName: String) :
        AIPlanProposalException("'$exerciseName' in '$dayName' must include a non-empty reason.")
}

/** Kind of change reported for an exercise inside an AI plan diff. */
enum class AIPlanChangeKind(val rawValue: String) {
    added("added"),
    removed("removed"),
    modified("modified"),
    reordered("reordered"),
    unchanged("unchanged"),
}

/** Diff entry describing how a single exercise changes between the current plan and a proposal. */
data class AIPlanExerciseChange(
    val dayName: String,
    val exerciseName: String,
    val kind: AIPlanChangeKind,
    val oldIndex: Int? = null,
    val newIndex: Int? = null,
    val oldSummary: String? = null,
    val newSummary: String? = null,
    val reason: String? = null,
) {
    val id: String
        get() = "$dayName::$exerciseName::${kind.rawValue}::${newIndex ?: -1}::${oldIndex ?: -1}"
}

/** Diff result for a single training day. */
data class AIPlanDayDiff(
    val name: String,
    val isNewDay: Boolean = false,
    val isRemovedDay: Boolean = false,
    val changes: List<AIPlanExerciseChange>,
)

/** Complete structured diff between the active [PlanVersion] and a validated [AIPlanProposal]. */
data class AIPlanDiff(
    val summary: String,
    val days: List<AIPlanDayDiff>,
) {
    val hasChanges: Boolean
        get() = days.any { day ->
            day.isNewDay ||
                day.isRemovedDay ||
                day.changes.any { it.kind != AIPlanChangeKind.unchanged }
        }
}

/** Result of applying a validated [AIPlanProposal]. */
data class AppliedAIPlanResult(
    val planVersion: PlanVersion,
    val newExercises: List<Exercise>,
)

/** Builds a self-contained offline "Export for AI" text containing only training data. */
object AIExporter {
    private val compactJson = Json {
        prettyPrint = false
        encodeDefaults = true
        explicitNulls = true
    }

    private val fullDateFormatter: DateTimeFormatter =
        DateTimeFormatter.ISO_LOCAL_DATE.withZone(ZoneOffset.UTC)

    @Serializable
    private data class HistorySet(
        val weight: Double? = null,
        val reps: Int? = null,
        val rir: Int? = null,
    )

    @Serializable
    private data class HistorySession(
        val date: String,
        val sets: List<HistorySet>,
    )

    @Serializable
    private data class VariantHistoryPayload(
        val equipment: String,
        val exercise: String,
        val gymAvailability: String,
        val name: String?,
        val sessions: List<HistorySession>,
        val settings: String,
        val weightKind: String,
    )

    /**
     * Generates the prompt + compact JSON training history covering the last [historyWeeks]
     * (clamped 6..8).
     */
    fun buildExportText(
        snapshot: GymDataSnapshot,
        activePlan: Plan? = null,
        now: Instant,
        historyWeeks: Int = 8,
        userRequest: String? = null,
    ): String {
        val clampedWeeks = historyWeeks.coerceIn(6, 8)
        val cutoff = now.minusSeconds(clampedWeeks.toLong() * 7L * 86_400L)
        val unit = snapshot.weightUnit
        val planToInclude = activePlan ?: snapshot.plans.firstOrNull()

        val exerciseById = snapshot.exercises.associateBy { it.id }
        val variantById = snapshot.variants.associateBy { it.id }

        val recentSessions =
            snapshot.sessions
                .filter { !it.startedAt.isBefore(cutoff) && !it.startedAt.isAfter(now) }
                .sortedBy { it.startedAt }

        val sessionsByVariant = LinkedHashMap<UUID, MutableList<HistorySession>>()
        for (session in recentSessions) {
            val dateString = fullDateFormatter.format(session.startedAt)
            for (entry in session.exercises) {
                val workingSets =
                    entry.sets
                        .filter { it.type == SetType.working }
                        .map {
                            HistorySet(
                                weight = it.weight?.let(unit::fromKilograms),
                                reps = it.reps,
                                rir = it.rir,
                            )
                        }
                if (workingSets.isEmpty()) continue
                sessionsByVariant
                    .getOrPut(entry.variantId) { mutableListOf() }
                    .add(HistorySession(date = dateString, sets = workingSets))
            }
        }

        val historyPayload =
            sessionsByVariant.entries
                .mapNotNull { (variantId, entries) ->
                    val variant = variantById[variantId] ?: return@mapNotNull null
                    val exercise = exerciseById[variant.exerciseId] ?: return@mapNotNull null
                    VariantHistoryPayload(
                        equipment = variant.equipment,
                        exercise = exercise.name,
                        gymAvailability = variant.gymAvailability.rawValue,
                        name = variant.name,
                        sessions = entries,
                        settings = variant.settings,
                        weightKind = variant.weightKind.rawValue,
                    )
                }
                .sortedWith(compareBy({ it.exercise }, { it.equipment }))

        val compactHistoryJson = compactJson.encodeToString(historyPayload)

        val lines = mutableListOf<String>()
        lines.add("# Training Plan Review Request")
        lines.add("")
        lines.add(
            "Please review my strength training plan and recent history below and respond with a JSON plan proposal matching formatVersion ${AIPlanProposal.CURRENT_FORMAT_VERSION}."
        )
        lines.add("Return ONLY valid JSON with this structure (no markdown fences needed):")
        lines.add(
            """{"formatVersion":1,"summary":"Short rationale","days":[{"name":"Day name","exercises":[{"exerciseName":"Name","sets":3,"repMin":8,"repMax":12,"restSeconds":90,"supersetGroup":null,"note":null,"reason":"Why this exercise is kept, changed, added, or removed"}]}]}"""
        )
        lines.add("Use \"restSeconds\": null to keep the default rest of the exercise.")
        lines.add("")
        lines.add("## Progression Rules")
        lines.add(
            "- Double progression per variant and training day (working sets only; warm-ups excluded)."
        )
        lines.add(
            "- If all working sets reach repMax at the working weight: increase load by one step next session. The target per set is the reps matching the estimated 10RM of the last session, from repMin to repMax."
        )
        lines.add(
            "- If a later set of the last session was heavier (at least repMin reps) with a higher estimated 10RM than the first: start the next session with its weight (default, can be turned off)."
        )
        lines.add("- Otherwise hold weight and add +1 rep per set (capped at repMax).")
        lines.add("- If the first working set falls below repMin: decrease one step next session.")
        lines.add(
            "- Three flat sessions at the same load flag stagnation (manual reset decision only): fewer reps at the same load if all sets are close to repMax, otherwise about 90 % of the load."
        )
        lines.add(
            "- After more than 2 weeks without an exercise: repeat the last session. If its primary muscles also rested for more than 3 weeks, a 10 % lighter load is offered (20 % after 6 weeks)."
        )
        lines.add("")
        lines.add("## Weight Unit")
        lines.add(unit.rawValue)
        lines.add("")

        lines.add("## Gyms & Variants")
        if (snapshot.gyms.isEmpty()) {
            lines.add("- No gyms configured.")
        } else {
            for (gym in snapshot.gyms) {
                lines.add("- Gym: ${gym.name}${if (gym.isInactive) " (no longer used)" else ""}")
            }
        }
        for (variant in snapshot.variants.sortedBy { it.equipment }) {
            val exName = exerciseById[variant.exerciseId]?.name ?: "Unknown"
            val availability =
                if (variant.gymAvailability == GymAvailability.allGyms) {
                    "all gyms"
                } else {
                    "${variant.gymIds.size} selected gym(s)"
                }
            val baseSuffix =
                variant.normalizedBaseWeight?.let { ", base ${unit.fromKilograms(it)}" } ?: ""
            val nameSuffix = variant.name?.let { " “$it”" } ?: ""
            val settingsSuffix =
                if (variant.settings.isEmpty()) "" else " | settings: ${variant.settings}"
            lines.add(
                "- $exName — ${variant.equipment}$nameSuffix (${variant.weightKind.rawValue}$baseSuffix, $availability)$settingsSuffix"
            )
        }
        lines.add("")

        lines.add("## Active Plan")
        val latestVersion = planToInclude?.latestVersion
        if (planToInclude != null && latestVersion != null) {
            lines.add("Plan: ${planToInclude.name}")
            for (day in latestVersion.days) {
                lines.add("### ${day.name}")
                day.exercises.forEachIndexed { index, ex ->
                    val name = exerciseById[ex.exerciseId]?.name ?: "Unknown"
                    val superset = ex.supersetGroup?.let { " [Superset $it]" } ?: ""
                    val rest =
                        ex.restSeconds?.let { ", rest ${it}s" }
                            ?: ", default rest ${snapshot.exercises.restSecondsOf(ex)}s"
                    lines.add(
                        "${index + 1}. $name: ${ex.sets}×${ex.repRange.min}-${ex.repRange.max}$rest$superset"
                    )
                }
            }
        } else {
            lines.add("No active plan yet.")
        }
        lines.add("")

        lines.add("## Recent History (last $clampedWeeks weeks, compact JSON)")
        lines.add(compactHistoryJson)

        val trimmedRequest = userRequest?.trim()
        if (!trimmedRequest.isNullOrEmpty()) {
            lines.add("")
            lines.add("## User Request")
            lines.add(trimmedRequest)
        }

        return lines.joinToString("\n")
    }
}

/**
 * Strictly validates pasted AI plan proposals, computes structured diffs, and applies them as a new
 * [PlanVersion].
 */
object AIPlanProposalValidator {
    private val strictJson = Json {
        ignoreUnknownKeys = false
    }

    private val probeJson = Json {
        ignoreUnknownKeys = true
    }

    /** Parses and validates the entire proposal JSON (all-or-nothing; never partially accepted). */
    fun parseAndValidate(rawJson: String): AIPlanProposal {
        val trimmed = stripOptionalCodeFence(rawJson)
        val element =
            try {
                probeJson.parseToJsonElement(trimmed)
            } catch (e: Exception) {
                throw AIPlanProposalException.InvalidJson(e.message ?: "Malformed JSON")
            }

        val obj =
            element as? JsonObject
                ?: throw AIPlanProposalException.InvalidJson(
                    "Top-level JSON value must be an object."
                )
        val versionElement =
            obj["formatVersion"] ?: throw AIPlanProposalException.MissingFormatVersion
        val version =
            try {
                val primitive = versionElement.jsonPrimitive
                if (primitive.isString)
                    throw AIPlanProposalException.InvalidJson("formatVersion must be an integer.")
                primitive.intOrNull
                    ?: throw AIPlanProposalException.InvalidJson(
                        "formatVersion must be an integer."
                    )
            } catch (e: AIPlanProposalException) {
                throw e
            } catch (_: Exception) {
                throw AIPlanProposalException.InvalidJson("formatVersion must be an integer.")
            }

        if (version != AIPlanProposal.CURRENT_FORMAT_VERSION) {
            throw AIPlanProposalException.UnsupportedFormatVersion(version)
        }

        val proposal =
            try {
                strictJson.decodeFromString(AIPlanProposal.serializer(), trimmed)
            } catch (e: Exception) {
                throw AIPlanProposalException.InvalidJson(
                    e.message ?: "Failed to decode AIPlanProposal"
                )
            }

        if (proposal.summary.trim().isEmpty()) throw AIPlanProposalException.EmptySummary
        if (proposal.days.isEmpty()) throw AIPlanProposalException.EmptyDays

        proposal.days.forEachIndexed { dayIndex, day ->
            val dayName = day.name.trim()
            if (dayName.isEmpty()) throw AIPlanProposalException.EmptyDayName(dayIndex)
            day.exercises.forEachIndexed { exIndex, ex ->
                val exName = ex.exerciseName.trim()
                if (exName.isEmpty())
                    throw AIPlanProposalException.EmptyExerciseName(dayName, exIndex)
                if (ex.sets < 1)
                    throw AIPlanProposalException.InvalidSetCount(dayName, exName, ex.sets)
                if (ex.repMin < 1 || ex.repMax < ex.repMin) {
                    throw AIPlanProposalException.InvalidRepRange(
                        dayName,
                        exName,
                        ex.repMin,
                        ex.repMax,
                    )
                }
                if (ex.restSeconds != null && ex.restSeconds < 0) {
                    throw AIPlanProposalException.InvalidRestSeconds(
                        dayName,
                        exName,
                        ex.restSeconds,
                    )
                }
                if (ex.supersetGroup != null && ex.supersetGroup < 1) {
                    throw AIPlanProposalException.InvalidSupersetGroup(
                        dayName,
                        exName,
                        ex.supersetGroup,
                    )
                }
                if (ex.reason.trim().isEmpty())
                    throw AIPlanProposalException.MissingReason(dayName, exName)
            }
        }

        return proposal
    }

    /** Computes a per-day, per-exercise diff comparing [currentVersion] against [proposal]. */
    fun diff(
        proposal: AIPlanProposal,
        currentVersion: PlanVersion?,
        exercises: List<Exercise>,
    ): AIPlanDiff {
        val exerciseNameById = exercises.associate { it.id to it.name }
        val currentDays = currentVersion?.days ?: emptyList()
        // Several days can have the same name, so each proposed day is compared with the next one
        // of
        // its name that is still unmatched.
        val unmatchedDayIndices =
            currentDays.indices.groupByTo(mutableMapOf<String, MutableList<Int>>()) {
                normalize(currentDays[it].name)
            }
        val matchedDayIndices = mutableSetOf<Int>()
        val dayDiffs = mutableListOf<AIPlanDayDiff>()

        data class OldEntry(
            val index: Int,
            val name: String,
            val summary: String,
            val sets: Int,
            val repMin: Int,
            val repMax: Int,
            val restSeconds: Int?,
            val supersetGroup: Int?,
            val note: String?,
        )

        for (proposedDay in proposal.days) {
            val dayKey = normalize(proposedDay.name)
            val oldDayIndex = unmatchedDayIndices[dayKey]?.removeFirstOrNull()
            if (oldDayIndex == null) {
                val addedChanges =
                    proposedDay.exercises.mapIndexed { idx, ex ->
                        AIPlanExerciseChange(
                            dayName = proposedDay.name,
                            exerciseName = ex.exerciseName,
                            kind = AIPlanChangeKind.added,
                            newIndex = idx,
                            newSummary = summarize(ex),
                            reason = ex.reason,
                        )
                    }
                dayDiffs.add(
                    AIPlanDayDiff(name = proposedDay.name, isNewDay = true, changes = addedChanges)
                )
                continue
            }

            matchedDayIndices.add(oldDayIndex)
            val oldDay = currentDays[oldDayIndex]

            val oldEntries =
                oldDay.exercises.mapIndexed { idx, ex ->
                    val name = exerciseNameById[ex.exerciseId] ?: "Unknown"
                    OldEntry(
                        index = idx,
                        name = name,
                        summary = summarize(ex),
                        sets = ex.sets,
                        repMin = ex.repRange.min,
                        repMax = ex.repRange.max,
                        restSeconds = ex.restSeconds,
                        supersetGroup = ex.supersetGroup,
                        note = ex.note,
                    )
                }

            val oldByKey = LinkedHashMap<String, OldEntry>()
            for (entry in oldEntries) {
                oldByKey.putIfAbsent(normalize(entry.name), entry)
            }
            val matchedOldKeys = mutableSetOf<String>()
            val changes = mutableListOf<AIPlanExerciseChange>()

            proposedDay.exercises.forEachIndexed { newIdx, newEx ->
                val key = normalize(newEx.exerciseName)
                val old = oldByKey[key]
                if (old == null) {
                    changes.add(
                        AIPlanExerciseChange(
                            dayName = proposedDay.name,
                            exerciseName = newEx.exerciseName,
                            kind = AIPlanChangeKind.added,
                            newIndex = newIdx,
                            newSummary = summarize(newEx),
                            reason = newEx.reason,
                        )
                    )
                    return@forEachIndexed
                }
                matchedOldKeys.add(key)
                val parametersChanged =
                    old.sets != newEx.sets ||
                        old.repMin != newEx.repMin ||
                        old.repMax != newEx.repMax ||
                        old.restSeconds != newEx.restSeconds ||
                        old.supersetGroup != newEx.supersetGroup ||
                        (old.note ?: "") != (newEx.note ?: "")

                val kind =
                    when {
                        parametersChanged -> AIPlanChangeKind.modified
                        old.index != newIdx -> AIPlanChangeKind.reordered
                        else -> AIPlanChangeKind.unchanged
                    }

                changes.add(
                    AIPlanExerciseChange(
                        dayName = proposedDay.name,
                        exerciseName = newEx.exerciseName,
                        kind = kind,
                        oldIndex = old.index,
                        newIndex = newIdx,
                        oldSummary = old.summary,
                        newSummary = summarize(newEx),
                        reason = newEx.reason,
                    )
                )
            }

            for (old in oldEntries) {
                if (normalize(old.name) !in matchedOldKeys) {
                    changes.add(
                        AIPlanExerciseChange(
                            dayName = proposedDay.name,
                            exerciseName = old.name,
                            kind = AIPlanChangeKind.removed,
                            oldIndex = old.index,
                            oldSummary = old.summary,
                        )
                    )
                }
            }

            dayDiffs.add(AIPlanDayDiff(name = proposedDay.name, changes = changes))
        }

        for ((index, oldDay) in currentDays.withIndex()) {
            if (index in matchedDayIndices) continue
            val removedChanges =
                oldDay.exercises.mapIndexed { idx, ex ->
                    AIPlanExerciseChange(
                        dayName = oldDay.name,
                        exerciseName = exerciseNameById[ex.exerciseId] ?: "Unknown",
                        kind = AIPlanChangeKind.removed,
                        oldIndex = idx,
                        oldSummary = summarize(ex),
                    )
                }
            dayDiffs.add(
                AIPlanDayDiff(name = oldDay.name, isRemovedDay = true, changes = removedChanges)
            )
        }

        return AIPlanDiff(summary = proposal.summary, days = dayDiffs)
    }

    /**
     * Converts an accepted [AIPlanProposal] into a brand new [PlanVersion] (plus any newly
     * introduced exercises). A day that matches one of [current] keeps its id, so that the cycle
     * and the history of the day go on. A proposal cannot state planned warm-up sets, so exercises
     * keep those of [current].
     */
    fun apply(
        proposal: AIPlanProposal,
        current: PlanVersion?,
        existingExercises: List<Exercise>,
        createdAt: Instant,
    ): AppliedAIPlanResult {
        val exerciseByKey = LinkedHashMap<String, Exercise>()
        for (ex in existingExercises) {
            exerciseByKey.putIfAbsent(normalize(ex.name), ex)
        }
        val newExercises = mutableListOf<Exercise>()

        val days =
            proposal.days.mapIndexed { dayIndex, day ->
                // Days with the same name are matched in their order, as in the diff.
                val dayOccurrence =
                    proposal.days.take(dayIndex).count {
                        normalize(it.name) == normalize(day.name)
                    }
                val currentDay =
                    current
                        ?.days
                        ?.filter { normalize(it.name) == normalize(day.name) }
                        ?.getOrNull(dayOccurrence)
                val planExercises = mutableListOf<PlanExercise>()
                day.exercises.forEach { ex ->
                    val key = normalize(ex.exerciseName)
                    val exercise =
                        exerciseByKey[key]
                            ?: run {
                                val created = Exercise(name = ex.exerciseName.trim())
                                exerciseByKey[key] = created
                                newExercises.add(created)
                                created
                            }
                    planExercises +=
                        PlanExercise(
                            exerciseId = exercise.id,
                            sets = ex.sets,
                            repRange = RepRange(min = ex.repMin, max = ex.repMax),
                            restSeconds = ex.restSeconds,
                            supersetGroup = ex.supersetGroup,
                            note = ex.note,
                            warmUpSets =
                                plannedWarmUpSets(
                                    exerciseId = exercise.id,
                                    occurrence =
                                        planExercises.count { it.exerciseId == exercise.id },
                                    days = listOfNotNull(currentDay) + current?.days.orEmpty(),
                                ),
                        )
                }
                TrainingDay(
                    id = currentDay?.id ?: UUID.randomUUID(),
                    name = day.name.trim(),
                    exercises = planExercises,
                )
            }

        val version =
            PlanVersion(
                createdAt = createdAt,
                reason = proposal.summary.trim(),
                days = days,
            )
        return AppliedAIPlanResult(planVersion = version, newExercises = newExercises)
    }

    /**
     * Takes the number from the first of [days] with the exercise. That is the day itself or,
     * because a proposal can rename days and move exercises, another one. [occurrence] counts
     * earlier entries on the proposed day.
     */
    private fun plannedWarmUpSets(
        exerciseId: UUID,
        occurrence: Int,
        days: List<TrainingDay>,
    ): Int =
        days
            .map { day -> day.exercises.filter { it.exerciseId == exerciseId } }
            .firstOrNull { it.isNotEmpty() }
            ?.getOrNull(occurrence)
            ?.warmUpSets ?: 0

    private fun normalize(raw: String): String = raw.trim().lowercase()

    private fun summarize(ex: PlanExercise): String {
        val parts = mutableListOf("${ex.sets}×${ex.repRange.min}–${ex.repRange.max}")
        ex.restSeconds?.let { parts.add("${it}s rest") }
        ex.supersetGroup?.let { parts.add("Superset $it") }
        return parts.joinToString(" · ")
    }

    private fun summarize(ex: AIPlanProposalExercise): String {
        val parts = mutableListOf("${ex.sets}×${ex.repMin}–${ex.repMax}")
        ex.restSeconds?.let { parts.add("${it}s rest") }
        ex.supersetGroup?.let { parts.add("Superset $it") }
        return parts.joinToString(" · ")
    }

    private fun stripOptionalCodeFence(raw: String): String {
        val trimmed = raw.trim()
        if (!trimmed.startsWith("```")) return trimmed
        val lines = trimmed.split("\n").toMutableList()
        if (lines.isNotEmpty() && lines[0].trim().startsWith("```")) {
            lines.removeAt(0)
        }
        if (lines.isNotEmpty() && lines.last().trim() == "```") {
            lines.removeAt(lines.lastIndex)
        }
        return lines.joinToString("\n").trim()
    }
}
