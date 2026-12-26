package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.PlanUpdate
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummary
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummaryEngine
import java.util.UUID

/** A saved workout whose result is shown before returning to the Training tab. */
data class CompletedWorkout(
    val session: WorkoutSession,
    val title: String,
    val summary: WorkoutSummary,
    val weightUnit: WeightUnit,
    /** Changes the user can take over into the plan; null when the workout followed it. */
    val planUpdate: PlanUpdate?,
) {
    companion object {
        fun from(
            session: WorkoutSession,
            title: String,
            snapshot: GymDataSnapshot,
            planUpdate: PlanUpdate? = null,
        ): CompletedWorkout {
            val unit = snapshot.weightUnitForGym(session.gymId)
            return CompletedWorkout(
                session = session,
                title = title,
                summary =
                    WorkoutSummaryEngine.summarize(
                        session,
                        snapshot.sessions,
                        snapshot.variants,
                        unit,
                    ),
                weightUnit = unit,
                planUpdate = planUpdate,
            )
        }
    }
}

/**
 * Name of the trained plan day, looked up in all plan versions. `null` for free workouts and
 * deleted plans.
 */
fun GymDataSnapshot.trainingDayName(session: WorkoutSession): String? =
    session.trainingDayId?.let(::trainingDayName)

/** Name of a plan day, looked up in all plan versions. `null` for deleted plans. */
fun GymDataSnapshot.trainingDayName(dayId: UUID): String? =
    plans
        .asSequence()
        .flatMap { it.versions }
        .flatMap { it.days }
        .firstOrNull { it.id == dayId }
        ?.name
