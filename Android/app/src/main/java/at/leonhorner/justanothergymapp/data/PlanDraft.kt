package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import java.time.Instant
import java.util.UUID

/** Input of the plan editor. Nothing is stored until the draft is turned into a plan version. */
data class PlanDraft(
    val name: String = "",
    val reason: String = "",
    val days: List<Day> = emptyList(),
    /** Planned number of cycles; null for a plan without an end. */
    val durationCycles: Int? = null,
) {
    data class Day(
        val id: UUID = UUID.randomUUID(),
        val name: String,
        val exercises: List<Exercise> = emptyList(),
    )

    data class Exercise(
        val exerciseId: UUID,
        val sets: Int = 3,
        val repMinText: String = "8",
        val repMaxText: String = "12",
        val restSecondsText: String = "90",
        val supersetGroup: Int? = null,
        val note: String = "",
    ) {
        /** Null while the two fields do not describe a range. */
        val repRange: RepRange?
            get() {
                val min = repMinText.toIntOrNull()?.takeIf { it >= 1 } ?: return null
                val max = repMaxText.toIntOrNull()?.takeIf { it >= min } ?: return null
                return RepRange(min = min, max = max)
            }
    }

    val isValid: Boolean
        get() = name.isNotBlank() && days.isNotEmpty() && days.all { day -> day.exercises.all { it.repRange != null } }

    fun updateDay(index: Int, change: (Day) -> Day): PlanDraft =
        copy(days = days.mapIndexed { i, day -> if (i == index) change(day) else day })

    fun updateExercise(dayIndex: Int, exerciseIndex: Int, change: (Exercise) -> Exercise): PlanDraft =
        updateDay(dayIndex) { day ->
            day.copy(exercises = day.exercises.mapIndexed { i, exercise -> if (i == exerciseIndex) change(exercise) else exercise })
        }

    fun moveDay(from: Int, to: Int): PlanDraft = copy(days = days.moved(from, to))

    fun moveExercise(dayIndex: Int, from: Int, to: Int): PlanDraft =
        updateDay(dayIndex) { it.copy(exercises = it.exercises.moved(from, to)) }

    fun removeDay(index: Int): PlanDraft = copy(days = days.filterIndexed { i, _ -> i != index })

    fun removeExercise(dayIndex: Int, exerciseIndex: Int): PlanDraft =
        updateDay(dayIndex) { day -> day.copy(exercises = day.exercises.filterIndexed { i, _ -> i != exerciseIndex }) }

    /** [dayFallback] names days whose name was left empty, so that their exercises are never dropped. */
    fun toVersion(createdAt: Instant, reasonFallback: String, dayFallback: (Int) -> String): PlanVersion = PlanVersion(
        createdAt = createdAt,
        reason = reason.trim().ifEmpty { reasonFallback },
        days = days.mapIndexed { index, day ->
            TrainingDay(
                id = day.id,
                name = day.name.trim().ifEmpty { dayFallback(index) },
                exercises = day.exercises.map { exercise ->
                    PlanExercise(
                        exerciseId = exercise.exerciseId,
                        sets = exercise.sets,
                        repRange = requireNotNull(exercise.repRange) { "Only a valid draft can be saved" },
                        restSeconds = exercise.restSecondsText.toIntOrNull(),
                        supersetGroup = exercise.supersetGroup,
                        note = exercise.note.trim().ifEmpty { null },
                    )
                },
            )
        },
    )

    companion object {
        /** [firstDayName] names the day that a new plan starts with. */
        fun of(plan: Plan?, firstDayName: String): PlanDraft {
            val days = plan?.latestVersion?.days.orEmpty().map { day ->
                Day(
                    id = day.id,
                    name = day.name,
                    exercises = day.exercises.map { exercise ->
                        Exercise(
                            exerciseId = exercise.exerciseId,
                            sets = exercise.sets,
                            repMinText = exercise.repRange.min.toString(),
                            repMaxText = exercise.repRange.max.toString(),
                            restSecondsText = exercise.restSeconds?.toString().orEmpty(),
                            supersetGroup = exercise.supersetGroup,
                            note = exercise.note.orEmpty(),
                        )
                    },
                )
            }
            return PlanDraft(
                name = plan?.name.orEmpty(),
                days = days.ifEmpty { listOf(Day(name = firstDayName)) },
                durationCycles = plan?.durationCycles,
            )
        }

        private fun <T> List<T>.moved(from: Int, to: Int): List<T> {
            if (from !in indices || to !in indices) return this
            return toMutableList().apply { add(to, removeAt(from)) }
        }
    }
}
