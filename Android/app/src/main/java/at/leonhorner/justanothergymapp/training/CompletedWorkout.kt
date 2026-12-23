package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummary
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummaryEngine

/** A saved workout whose result is shown before returning to the Training tab. */
data class CompletedWorkout(val title: String, val summary: WorkoutSummary, val weightUnit: WeightUnit) {
    companion object {
        fun from(session: WorkoutSession, title: String, snapshot: GymDataSnapshot): CompletedWorkout {
            val unit = snapshot.weightUnitForGym(session.gymId)
            return CompletedWorkout(
                title = title,
                summary = WorkoutSummaryEngine.summarize(session, snapshot.sessions, snapshot.variants, unit),
                weightUnit = unit,
            )
        }
    }
}

/** Name of the trained plan day, looked up in all plan versions. `null` for free workouts and deleted plans. */
fun GymDataSnapshot.trainingDayName(session: WorkoutSession): String? {
    val dayId = session.trainingDayId ?: return null
    return plans.asSequence().flatMap { it.versions }.flatMap { it.days }.firstOrNull { it.id == dayId }?.name
}
