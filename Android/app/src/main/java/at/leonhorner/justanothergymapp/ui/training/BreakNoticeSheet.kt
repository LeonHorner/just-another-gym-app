package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import java.util.UUID

/**
 * Asks at the start of a workout after a long break whether to begin with lighter weights. Closing
 * it leaves the decision to the suggestion of each exercise.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BreakNoticeSheet(
    controller: ActiveWorkoutController,
    store: GymStore,
    snapshot: GymDataSnapshot,
) {
    val workout by controller.state.collectAsState()
    val names = snapshot.exercises.associate { it.id to it.name }
    ModalBottomSheet(
        onDismissRequest = controller::dismissBreakNotice,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                stringResource(R.string.workout_break_title),
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
            )
            Text(
                stringResource(R.string.workout_break_message),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Column(
                modifier =
                    Modifier.weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                workout.exercises.forEach { item ->
                    item.breakWeeks?.let { weeks ->
                        BreakRow(
                            name = names[item.exerciseId].orEmpty(),
                            weeks = weeks,
                        ) {
                            WeightChange(item, snapshot, workout.gymId)
                        }
                    }
                }
            }
            Button(
                onClick = { controller.applyAllBreakWeights(store) },
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
            ) {
                Text(stringResource(R.string.workout_break_apply_all))
            }
            GymOutlinedButton(
                onClick = controller::dismissBreakNotice,
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
            ) {
                Text(stringResource(R.string.workout_break_decide_each))
            }
            TextButton(
                onClick = controller::keepAllWeightsAfterBreak,
                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
            ) {
                Text(stringResource(R.string.workout_break_keep_all))
            }
        }
    }
}

@Composable
private fun BreakRow(name: String, weeks: Int, change: @Composable () -> Unit) {
    Column(modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        Text(
            name,
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = FontWeight.SemiBold,
        )
        Text(
            stringResource(R.string.workout_break_last_done, weeks),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        change()
    }
}

@Composable
private fun WeightChange(item: ActiveExerciseItem, snapshot: GymDataSnapshot, gymId: UUID?) {
    val style = MaterialTheme.typography.bodyMedium
    val current = item.workingWeight
    if (!item.hasOpenBreakWeight || current == null) {
        Text(stringResource(R.string.workout_break_unchanged), style = style)
        return
    }
    val kind =
        snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind ?: WeightKind.absolute
    val unit = snapshot.weightUnitForGym(gymId)
    val new = AppFormatting.formatWeight(item.resetWeight, kind, unit)
    val spoken =
        stringResource(
            R.string.workout_break_change,
            new,
            AppFormatting.formatWeight(current, kind, unit),
        )
    Text(
        buildAnnotatedString {
            withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) {
                append(AppFormatting.formatSignedWeightCell(current, kind, unit))
            }
            append(" → $new")
        },
        style = style,
        modifier = Modifier.clearAndSetSemantics { contentDescription = spoken },
    )
}
