package at.leonhorner.justanothergymapp.core.model

import java.time.Instant
import java.util.UUID

/** State of a training day in the current cycle. */
enum class PlanDayState {
    TRAINED,
    SKIPPED,
    NEXT,
    OPEN,
}

/** What starting a day means that was already finished before. */
enum class PlanDayRestart {
    /** The day was already trained in the current cycle, so the cycle does not advance. */
    ALREADY_TRAINED,

    /** The day was skipped, so training it now makes it up. */
    MAKES_UP_SKIP,
}

/** Where the user is in the rotation of a plan. */
data class PlanCycleStatus(
    /** Number of the current cycle, starting at 1. */
    val number: Int,
    /** Days of the latest plan version trained in the current cycle. */
    val trainedDayIds: Set<UUID>,
    /** Days of the latest plan version skipped, and not trained, in the current cycle. */
    val skippedDayIds: Set<UUID>,
    val totalDayCount: Int,
    val nextDay: TrainingDay,
    /**
     * Most recent skip that can still be undone: from the current cycle, or the skip that completed
     * the previous cycle as long as the current cycle is untouched.
     */
    val undoableSkip: SkippedTrainingDay?,
    /** Planned number of cycles; null for a plan without an end. */
    val durationCycles: Int? = null,
) {
    val completedCycleCount: Int
        get() = number - 1

    val finishedDayCount: Int
        get() = trainedDayIds.size + skippedDayIds.size

    /** True once all planned cycles are complete. The plan can still be continued. */
    val isDurationCompleted: Boolean
        get() = durationCycles != null && completedCycleCount >= durationCycles

    fun dayState(dayId: UUID): PlanDayState =
        when (dayId) {
            in trainedDayIds -> PlanDayState.TRAINED
            in skippedDayIds -> PlanDayState.SKIPPED
            nextDay.id -> PlanDayState.NEXT
            else -> PlanDayState.OPEN
        }

    /**
     * Null for a day that simply counts for the current cycle. Includes the day whose skip
     * completed the previous cycle: training it next still belongs to that cycle.
     */
    fun restart(dayId: UUID): PlanDayRestart? =
        when {
            dayId in trainedDayIds -> PlanDayRestart.ALREADY_TRAINED
            dayId in skippedDayIds -> PlanDayRestart.MAKES_UP_SKIP
            // With a single training day, a workout after the skip counts for the new cycle.
            totalDayCount > 1 && undoableSkip?.trainingDayId == dayId ->
                PlanDayRestart.MAKES_UP_SKIP
            else -> null
        }
}

/**
 * Derives the training cycle of a plan. A cycle is complete once every training day was trained or
 * skipped, independent of weekdays and calendar weeks.
 */
object PlanCycle {
    /**
     * Returns null when the latest version has no training days. Free workouts and sessions of
     * other plans are ignored.
     */
    fun status(plan: Plan, sessions: List<WorkoutSession>): PlanCycleStatus? {
        val latest = plan.latestVersion ?: return null
        val firstDay = latest.days.firstOrNull() ?: return null

        val progress = Progress()
        for (event in events(plan, sessions)) {
            progress.record(event)
            progress.completeCycleIfNeeded(event.version.days)
        }
        // A newer version may no longer contain the days that were still open.
        progress.completeCycleIfNeeded(latest.days)

        val latestIds = latest.days.map { it.id }.toSet()
        return PlanCycleStatus(
            number = progress.number,
            trainedDayIds = progress.trained intersect latestIds,
            skippedDayIds =
                (progress.skips.map { it.trainingDayId }.toSet() - progress.trained) intersect
                    latestIds,
            totalDayCount = latest.days.size,
            nextDay = nextOpenDay(latest.days, progress.lastDayId, progress.finished) ?: firstDay,
            undoableSkip = progress.undoableSkip?.takeIf { it.trainingDayId in latestIds },
            durationCycles = plan.durationCycles?.takeIf { it >= 1 },
        )
    }

    /**
     * Next day of a single plan version without skipped days. Prefer [status], which includes them.
     */
    fun nextTrainingDay(planVersion: PlanVersion, sessions: List<WorkoutSession>): TrainingDay? =
        status(Plan(name = "", versions = listOf(planVersion)), sessions)?.nextDay

    /** First open day after the last finished one in the fixed order, starting over at the end. */
    private fun nextOpenDay(
        days: List<TrainingDay>,
        lastDayId: UUID?,
        finished: Set<UUID>,
    ): TrainingDay? {
        val start = days.indexOfFirst { it.id == lastDayId } + 1
        return (days.drop(start) + days.take(start)).firstOrNull { it.id !in finished }
    }

    private class Event(
        val date: Instant,
        val dayId: UUID,
        val skip: SkippedTrainingDay?,
        val version: PlanVersion,
    )

    private fun events(plan: Plan, sessions: List<WorkoutSession>): List<Event> {
        val versions = plan.versions.sortedBy { it.createdAt }

        // The version the day belonged to at that time, because an edited plan keeps the ids of its
        // days.
        fun planVersion(dayId: UUID, id: UUID?, date: Instant): PlanVersion? {
            val candidates = versions.filter { version -> version.days.any { it.id == dayId } }
            return candidates.firstOrNull { it.id == id }
                ?: candidates.lastOrNull { !it.createdAt.isAfter(date) }
                ?: candidates.firstOrNull()
        }

        val trained = sessions.mapNotNull { session ->
            val dayId = session.trainingDayId ?: return@mapNotNull null
            val version =
                planVersion(dayId, session.planVersionId, session.startedAt)
                    ?: return@mapNotNull null
            Event(session.startedAt, dayId, null, version)
        }
        val skipped =
            plan.skippedDays.mapNotNull { skip ->
                val version =
                    planVersion(skip.trainingDayId, null, skip.skippedAt) ?: return@mapNotNull null
                Event(skip.skippedAt, skip.trainingDayId, skip, version)
            }
        return (trained + skipped).sortedBy { it.date }
    }

    private class Progress {
        var number = 1
            private set

        var trained = emptySet<UUID>()
            private set

        var skips = emptyList<SkippedTrainingDay>()
            private set

        var lastDayId: UUID? = null
            private set

        /**
         * The skip that completed the previous cycle, while nothing happened in the current one.
         */
        private var completingSkip: SkippedTrainingDay? = null

        val finished: Set<UUID>
            get() = trained + skips.map { it.trainingDayId }

        val undoableSkip: SkippedTrainingDay?
            get() =
                if (finished.isEmpty()) completingSkip
                else skips.lastOrNull { it.trainingDayId !in trained }

        fun record(event: Event) {
            val previousSkip = completingSkip
            completingSkip = null
            if (event.skip != null) {
                skips = skips + event.skip
            } else if (event.dayId == previousSkip?.trainingDayId && event.version.days.size > 1) {
                // Training the skipped day after all still belongs to the cycle that the skip
                // completed.
                return
            } else {
                trained = trained + event.dayId
            }
            lastDayId = event.dayId
        }

        fun completeCycleIfNeeded(days: List<TrainingDay>) {
            if (finished.isEmpty() || days.any { it.id !in finished }) return
            completingSkip = skips.lastOrNull {
                it.trainingDayId == lastDayId && it.trainingDayId !in trained
            }
            number += 1
            trained = emptySet()
            skips = emptyList()
        }
    }
}
