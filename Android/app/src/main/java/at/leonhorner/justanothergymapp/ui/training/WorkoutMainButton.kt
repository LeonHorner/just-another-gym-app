package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutState

/** Main button of the workout: check off the next set, go on with the next exercise or finish. */
@Composable
fun WorkoutMainButton(
    controller: ActiveWorkoutController,
    workout: ActiveWorkoutState,
    storeState: GymStoreState,
    weightUnit: WeightUnit,
    onCheckOff: (exerciseIndex: Int, setIndex: Int) -> Unit,
    onEditSet: (exerciseIndex: Int, setIndex: Int) -> Unit,
    onFinish: () -> Unit,
) {
    if (workout.allPlannedSetsCompleted) {
        PrimaryWorkoutButton(
            icon = Icons.Filled.Flag,
            label = stringResource(R.string.workout_finish_button),
            onClick = onFinish,
        )
    } else {
        val exerciseIndex = workout.selectedExerciseIndex
        // Indices come from the drawn state, because the controller can already be one step ahead.
        val setIndex = workout.currentExercise?.takeUnless { it.isSkipped }?.nextUnloggedSetIndex
        val nextExerciseIndex = workout.nextOpenExerciseIndex(exerciseIndex)
        if (setIndex == null && nextExerciseIndex != null) {
            PrimaryWorkoutButton(
                icon = Icons.AutoMirrored.Filled.ArrowForward,
                label =
                    stringResource(
                        R.string.workout_continue_to,
                        storeState.snapshot.exercises
                            .firstOrNull {
                                it.id == workout.exercises[nextExerciseIndex].exerciseId
                            }
                            ?.name ?: "—",
                    ),
                onClick = { controller.selectExercise(nextExerciseIndex) },
            )
        } else if (setIndex != null && controller.isSetCheckOffEnabled(exerciseIndex, setIndex)) {
            val item = workout.exercises[exerciseIndex]
            val row = item.sets[setIndex]
            val kind =
                storeState.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
            if (
                row.weight == null && row.suggestedWeight == null && kind != WeightKind.bodyweight
            ) {
                // Without a weight the set would not count for the next suggestion.
                PrimaryWorkoutButton(
                    icon = Icons.Filled.Edit,
                    label = stringResource(R.string.workout_enter_weight),
                    onClick = { onEditSet(exerciseIndex, setIndex) },
                )
            } else {
                PrimaryWorkoutButton(
                    icon = Icons.Filled.Check,
                    label = checkOffLabel(item, setIndex, storeState, weightUnit),
                    onClick = { onCheckOff(exerciseIndex, setIndex) },
                )
            }
        }
    }
}

/** The one action that matters now, always at the same place within reach of the thumb. */
@Composable
private fun PrimaryWorkoutButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        modifier =
            Modifier.fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp)
                .heightIn(min = 56.dp),
    ) {
        Icon(icon, contentDescription = null)
        Spacer(Modifier.width(8.dp))
        Text(label, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
    }
}

/** Names the set and its values, for example "Check off set 2 (70 kg × 8)". */
@Composable
private fun checkOffLabel(
    item: ActiveExerciseItem,
    setIndex: Int,
    state: GymStoreState,
    unit: WeightUnit,
): String {
    val row = item.sets[setIndex]
    val kind =
        state.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
            ?: WeightKind.absolute
    val weight = row.weight ?: row.suggestedWeight
    val values =
        listOfNotNull(
                weight
                    ?.takeIf { kind != WeightKind.bodyweight }
                    ?.let { AppFormatting.formatWeight(it, kind, unit) },
                (row.reps ?: row.suggestedReps)?.toString(),
            )
            .joinToString(" × ")
    if (values.isEmpty()) return stringResource(R.string.workout_log_set)
    if (row.type == SetType.warmUp) return stringResource(R.string.workout_check_off_warmup, values)
    val number = item.sets.take(setIndex + 1).count { it.type == SetType.working }
    return stringResource(R.string.workout_check_off_set, "$number", values)
}
