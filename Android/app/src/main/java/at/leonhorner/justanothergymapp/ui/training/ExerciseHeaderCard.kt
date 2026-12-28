package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.usesPlateCalculator
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import java.util.UUID

/**
 * Card above the sets of an exercise: name, variant, target, machine settings, plates and the
 * reason for the suggested weight.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ExerciseHeaderCard(
    exerciseName: String,
    item: ActiveExerciseItem,
    variant: Variant?,
    gym: Gym?,
    weightUnit: WeightUnit,
    suggestsWeights: Boolean,
    darkTheme: Boolean,
    onOpenDetails: () -> Unit,
    onLinkSuperset: () -> Unit,
    onToggleSkip: () -> Unit,
    onSubstitute: () -> Unit,
    onRemove: () -> Unit,
    onEditTarget: () -> Unit,
    onEditSettings: (UUID) -> Unit,
    onChoosePlateSet: (UUID) -> Unit,
    onApplyReset: () -> Unit,
    onKeepWeight: () -> Unit,
    variantChooser: @Composable () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    GymSectionCard(onClick = onOpenDetails) {
        Row(verticalAlignment = Alignment.Top) {
            ExerciseTitle(
                name = exerciseName,
                // The first line is level with the button.
                modifier = Modifier.weight(1f).padding(vertical = 10.dp),
            )
            ExerciseActionsMenu(
                isSkipped = item.isSkipped,
                onOpenDetails = onOpenDetails,
                onLinkSuperset = onLinkSuperset,
                onToggleSkip = onToggleSkip,
                onSubstitute = onSubstitute,
                onRemove = onRemove,
            )
        }
        if (item.isSkipped) {
            GymTagPill(text = stringResource(R.string.workout_skipped))
        }
        Spacer(Modifier.height(4.dp))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            variantChooser()
            TextButton(
                onClick = onEditTarget,
                contentPadding = PaddingValues(horizontal = 4.dp),
            ) {
                Text(
                    style = MaterialTheme.typography.labelMedium,
                    text =
                        stringResource(
                            R.string.workout_target_range,
                            AppFormatting.formatRepRange(item.repRange),
                        ),
                )
            }
        }

        if (
            variant != null &&
                (variant.settings.isNotBlank() ||
                    EquipmentCatalog.offersSettings(variant.equipment))
        ) {
            MachineSettingsRow(
                settings = variant.settings,
                onEdit = { onEditSettings(variant.id) },
            )
        }

        val nextWeight =
            item.sets
                .firstOrNull { it.type == SetType.working && !it.isCompleted }
                ?.let { it.weight ?: it.suggestedWeight }
        if (variant != null && gym != null && variant.usesPlateCalculator) {
            val nextSet =
                item.nextUnloggedSetIndex?.let(item.sets::get)
                    ?: item.sets.lastOrNull { it.type == SetType.working }
            Spacer(Modifier.height(8.dp))
            PlateLoadButton(
                variant = variant,
                gym = gym,
                weight = nextSet?.let { it.weight ?: it.suggestedWeight },
                unit = weightUnit,
                darkTheme = darkTheme,
                onClick = { onChoosePlateSet(variant.id) },
            )
        } else {
            variant?.machineLoadBreakdown(nextWeight)?.let { breakdown ->
                Spacer(Modifier.height(6.dp))
                GymTagPill(
                    text =
                        AppFormatting.formatMachineLoadCue(
                            breakdown,
                            weightUnit,
                            isGerman,
                        )
                )
            }
        }

        if (suggestsWeights) {
            Spacer(Modifier.height(8.dp))
            // The reset suggestion names the reason itself.
            if (!item.suggestsReset) {
                Text(
                    text =
                        AppFormatting.rationaleText(
                            item.rationale,
                            isGerman,
                        ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                ResetSuggestion(
                    item,
                    variant?.weightKind ?: WeightKind.absolute,
                    weightUnit,
                    darkTheme,
                    onApplyReset,
                    onKeepWeight,
                )
            }
        }
    }
}

/** The arrow shows that a tap opens something. It follows the last word of a long name. */
@Composable
private fun ExerciseTitle(name: String, modifier: Modifier = Modifier) {
    val arrow = "arrow"
    Text(
        text =
            buildAnnotatedString {
                append("$name\u00A0")
                appendInlineContent(arrow)
            },
        inlineContent =
            mapOf(
                arrow to
                    InlineTextContent(
                        Placeholder(1.em, 1.em, PlaceholderVerticalAlign.TextCenter)
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.fillMaxSize().testTag(EXERCISE_TITLE_ARROW_TAG),
                        )
                    }
            ),
        style = MaterialTheme.typography.titleLarge,
        // A screen reader only reads the name.
        modifier = modifier.semantics { text = AnnotatedString(name) },
    )
}

const val EXERCISE_TITLE_ARROW_TAG = "exerciseTitleArrow"

/** Actions for the current exercise that only affect the running workout. */
@Composable
private fun ExerciseActionsMenu(
    isSkipped: Boolean,
    onOpenDetails: () -> Unit,
    onLinkSuperset: () -> Unit,
    onToggleSkip: () -> Unit,
    onSubstitute: () -> Unit,
    onRemove: () -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.workout_exercise_actions),
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.exercises_details_header)) },
                leadingIcon = { Icon(Icons.Outlined.Info, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onOpenDetails()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_superset_title)) },
                leadingIcon = { Icon(Icons.Filled.Link, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onLinkSuperset()
                },
            )
            HorizontalDivider()
            DropdownMenuItem(
                text = {
                    Text(
                        stringResource(
                            if (isSkipped) R.string.workout_restore_exercise
                            else R.string.workout_skip
                        )
                    )
                },
                leadingIcon = {
                    Icon(
                        if (isSkipped) Icons.AutoMirrored.Filled.Undo else Icons.Filled.SkipNext,
                        contentDescription = null,
                    )
                },
                onClick = {
                    isOpen = false
                    onToggleSkip()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_substitute)) },
                leadingIcon = { Icon(Icons.Filled.SwapHoriz, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onSubstitute()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_remove_exercise)) },
                leadingIcon = { Icon(Icons.Filled.Delete, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onRemove()
                },
            )
        }
    }
}
