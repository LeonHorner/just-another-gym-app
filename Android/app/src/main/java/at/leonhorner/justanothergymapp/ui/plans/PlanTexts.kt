package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Link
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.restSecondsOf
import at.leonhorner.justanothergymapp.data.AppFormatting

/** Exercises and working sets of a training day, for example "5 exercises · 15 sets". */
@Composable
internal fun daySummary(exerciseCount: Int, setCount: Int): String =
    pluralStringResource(R.plurals.exercise_count, exerciseCount, exerciseCount) +
        " · " +
        pluralStringResource(R.plurals.plans_sets_count, setCount, setCount)

@Composable
internal fun daySummary(day: TrainingDay): String =
    daySummary(day.exercises.size, day.exercises.sumOf { it.sets })

/**
 * Sets, repetitions, rest and warm-up sets, for example "3×8–12 · 90 s". Takes the rest from
 * [exercises] if the plan sets none.
 */
@Composable
internal fun planExerciseSummary(exercise: PlanExercise, exercises: List<Exercise>): String =
    planExerciseSummary(
        exercise.sets,
        AppFormatting.formatRepRange(exercise.repRange),
        exercises.restSecondsOf(exercise),
        exercise.warmUpSets,
    )

@Composable
internal fun planExerciseSummary(
    sets: Int,
    reps: String,
    restSeconds: Int,
    warmUpSets: Int,
): String =
    listOfNotNull(
            "$sets×$reps",
            "$restSeconds s",
            warmUpSets
                .takeIf { it > 0 }
                ?.let { pluralStringResource(R.plurals.plans_warmup_sets_count, it, it) },
        )
        .joinToString(" · ")

/** Marks an exercise that belongs to a superset. */
@Composable
internal fun SupersetIcon() {
    Icon(
        Icons.Filled.Link,
        contentDescription = stringResource(R.string.workout_superset_title),
        tint = MaterialTheme.colorScheme.primary,
        modifier = Modifier.size(18.dp),
    )
}
