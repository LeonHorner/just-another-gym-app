package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.LinkOff
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.stepTarget
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.UndoBanner
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseInstructionsText
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import java.time.Duration
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ActiveExerciseDetailSheet(
    exercise: Exercise,
    variant: Variant?,
    item: ActiveExerciseItem,
    weightUnit: WeightUnit,
    store: GymStore,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val isGerman = AppFormatting.isGermanLocale()
    val recentSessions =
        remember(variant?.id, state.snapshot.sessions) {
            if (variant == null) emptyList()
            else
                state.snapshot.sessions
                    .sortedByDescending { it.startedAt }
                    .mapNotNull { s ->
                        val sets =
                            s.exercises
                                .filter { it.variantId == variant.id }
                                .flatMap { it.sets }
                                .filter { it.type == SetType.working }
                        if (sets.isEmpty()) null else s to sets
                    }
                    .take(5)
        }

    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    }

    var showVariantEditor by remember { mutableStateOf(false) }

    GymFullScreenSheet(
        title = exercise.name,
        onDismiss = onDismiss,
        actions = {
            if (variant != null) {
                // A label would leave hardly any room for the name of the exercise with large text.
                IconButton(onClick = { showVariantEditor = true }) {
                    Icon(
                        Icons.Filled.Edit,
                        contentDescription = stringResource(R.string.variants_edit),
                    )
                }
            }
        },
        titleMaxLines = 2,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val instructions = variant?.let(store::instructions)
            val hasDetails =
                instructions != null ||
                    recentSessions.isNotEmpty() ||
                    exercise.description.isNotBlank() ||
                    exercise.primaryMuscles.isNotEmpty() ||
                    exercise.secondaryMuscles.isNotEmpty() ||
                    !variant?.settings.isNullOrBlank() ||
                    item.note.isNotBlank()
            if (!hasDetails) {
                item {
                    GymEmptyStateCard(
                        icon = Icons.Outlined.Info,
                        title = stringResource(R.string.exercise_no_details_title),
                        subtitle = stringResource(R.string.exercise_no_details_subtitle),
                    )
                }
            }
            instructions?.let { instructions ->
                item {
                    GymSectionCard(header = stringResource(R.string.exercises_instructions)) {
                        ExerciseInstructionsText(instructions)
                    }
                }
            }
            if (exercise.primaryMuscles.isNotEmpty() || exercise.secondaryMuscles.isNotEmpty()) {
                item {
                    GymSectionCard(header = stringResource(R.string.exercises_primary_muscles)) {
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            exercise.primaryMuscles.forEach {
                                GymTagPill(text = AppFormatting.localizedMuscle(it, isGerman))
                            }
                            exercise.secondaryMuscles.forEach {
                                GymTagPill(
                                    text = AppFormatting.localizedMuscle(it, isGerman),
                                    containerColor = MaterialTheme.colorScheme.surfaceVariant,
                                    contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }
            }
            if (exercise.description.isNotBlank()) {
                item {
                    GymSectionCard(header = stringResource(R.string.exercises_description_label)) {
                        Text(exercise.description, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
            if (variant != null && variant.settings.isNotBlank()) {
                item {
                    GymSectionCard(header = stringResource(R.string.variants_settings_label)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                Icons.Filled.Tune,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                            )
                            Spacer(Modifier.width(8.dp))
                            Text(variant.settings, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                }
            }
            if (recentSessions.isNotEmpty()) {
                item {
                    GymSectionCard(header = stringResource(R.string.workout_recent_history)) {
                        recentSessions.forEach { (session, sets) ->
                            val summary =
                                sets.joinToString("  ·  ") {
                                    AppFormatting.formatSetCompact(
                                        it,
                                        variant?.weightKind ?: WeightKind.absolute,
                                        weightUnit,
                                    )
                                }
                            // The exercises done before explain different values.
                            val title = workoutTitle(session, state.snapshot)
                            val date = dateFormatter.format(session.startedAt)
                            Column(modifier = Modifier.padding(vertical = 4.dp)) {
                                Text(
                                    text = "$title · $date",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Text(text = summary, style = MaterialTheme.typography.bodyMedium)
                            }
                        }
                    }
                }
            }
            if (item.note.isNotBlank()) {
                item {
                    GymSectionCard(header = stringResource(R.string.plans_note)) {
                        Text(item.note, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }

    if (showVariantEditor) {
        VariantEditorSheet(
            store = store,
            exerciseId = exercise.id,
            existingVariant = variant,
            weightUnit = weightUnit,
            onDismiss = { showVariantEditor = false },
        )
    }
}

@Composable
fun DayOverviewSheet(
    controller: ActiveWorkoutController,
    store: GymStore,
    onAddExercise: () -> Unit,
    onFinish: () -> Unit,
    onDismiss: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val storeState by store.state.collectAsState()
    val exerciseNameById = storeState.snapshot.exercises.associate { it.id to it.name }

    GymFullScreenSheet(
        title = stringResource(R.string.workout_overview_title),
        onDismiss = onDismiss,
        actions = {
            IconButton(onClick = onAddExercise) {
                Icon(
                    Icons.Filled.Add,
                    contentDescription = stringResource(R.string.plans_add_exercise),
                )
            }
        },
        bottomBar = {
            Column(modifier = Modifier.fillMaxWidth().navigationBarsPadding()) {
                if (workout.undoRemovedExercise != null) {
                    UndoBanner(
                        message = stringResource(R.string.workout_exercise_removed),
                        onUndo = controller::restoreRemovedExercise,
                        onDismiss = controller::dismissUndo,
                    )
                }
                FilledTonalButton(
                    onClick = onFinish,
                    colors =
                        ButtonDefaults.filledTonalButtonColors(
                            containerColor = MaterialTheme.colorScheme.primaryContainer,
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                        ),
                    modifier =
                        Modifier.fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                            .heightIn(min = 48.dp),
                ) {
                    Icon(Icons.Filled.Flag, contentDescription = null)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        stringResource(R.string.workout_finish_button),
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            itemsIndexed(workout.exercises, key = { _, item -> item.id }) { idx, item ->
                SwipeToRemove(
                    onRemove = {
                        controller.removeExercise(
                            controller.state.value.exercises.indexOfFirst { it.id == item.id }
                        )
                    }
                ) {
                    GymSectionCard(
                        modifier =
                            Modifier.clickable {
                                controller.selectExercise(idx)
                                onDismiss()
                            }
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            GymTagPill(text = controller.pillLabel(idx))
                            Spacer(Modifier.width(8.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = exerciseNameById[item.exerciseId] ?: "—",
                                    style =
                                        MaterialTheme.typography.titleSmall.copy(
                                            fontWeight = FontWeight.SemiBold
                                        ),
                                    textDecoration =
                                        if (item.isSkipped) TextDecoration.LineThrough else null,
                                )
                                val done =
                                    item.sets.count { it.type == SetType.working && it.isCompleted }
                                val total = item.sets.count { it.type == SetType.working }
                                Text(
                                    text =
                                        listOfNotNull(
                                                storeState.variantLabel(item.variantId),
                                                if (item.isSkipped)
                                                    stringResource(R.string.workout_skipped)
                                                else "$done/$total",
                                            )
                                            .joinToString(" · "),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            val earlier = workout.exercises.stepTarget(idx, later = false)
                            val later = workout.exercises.stepTarget(idx, later = true)
                            IconButton(
                                enabled = earlier != null,
                                onClick = { earlier?.let { controller.moveExercise(idx, it) } },
                            ) {
                                Icon(
                                    Icons.Filled.ArrowUpward,
                                    contentDescription = stringResource(R.string.common_move_up),
                                )
                            }
                            IconButton(
                                enabled = later != null,
                                onClick = { later?.let { controller.moveExercise(idx, it) } },
                            ) {
                                Icon(
                                    Icons.Filled.ArrowDownward,
                                    contentDescription = stringResource(R.string.common_move_down),
                                )
                            }
                            IconButton(onClick = { controller.toggleSkipExercise(idx) }) {
                                Icon(
                                    if (item.isSkipped) Icons.AutoMirrored.Filled.Undo
                                    else Icons.Filled.SkipNext,
                                    contentDescription =
                                        stringResource(
                                            if (item.isSkipped) R.string.workout_restore_exercise
                                            else R.string.workout_skip
                                        ),
                                )
                            }
                        }
                    }
                }
            }
            item {
                FilledTonalButton(
                    onClick = onAddExercise,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                ) {
                    Icon(Icons.Filled.Add, contentDescription = null)
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.plans_add_exercise))
                }
            }
        }
    }
}

/** Swiping from right to left removes the row. TalkBack offers the same as a custom action. */
@Composable
private fun SwipeToRemove(onRemove: () -> Unit, content: @Composable () -> Unit) {
    val currentOnRemove by rememberUpdatedState(onRemove)
    val removeLabel = stringResource(R.string.workout_remove_exercise)
    val state =
        rememberSwipeToDismissBoxState(
            confirmValueChange = { value ->
                if (value == SwipeToDismissBoxValue.EndToStart) currentOnRemove()
                // The row leaves the list on its own. Staying settled keeps it visible when the
                // removal is undone.
                false
            }
        )
    SwipeToDismissBox(
        state = state,
        enableDismissFromStartToEnd = false,
        backgroundContent = {
            Box(
                contentAlignment = Alignment.CenterEnd,
                modifier =
                    Modifier.fillMaxSize()
                        // Only while swiping, otherwise the color shows at the rounded corners of
                        // the row.
                        .background(
                            if (state.dismissDirection == SwipeToDismissBoxValue.EndToStart) {
                                MaterialTheme.colorScheme.errorContainer
                            } else {
                                Color.Transparent
                            },
                            MaterialTheme.shapes.large,
                        )
                        .padding(horizontal = 20.dp),
            ) {
                if (state.dismissDirection == SwipeToDismissBoxValue.EndToStart) {
                    Icon(
                        Icons.Filled.Delete,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onErrorContainer,
                    )
                }
            }
        },
        modifier =
            Modifier.semantics {
                customActions =
                    listOf(
                        CustomAccessibilityAction(removeLabel) {
                            currentOnRemove()
                            true
                        }
                    )
            },
    ) {
        content()
    }
}

@Composable
fun LinkSupersetSheet(
    controller: ActiveWorkoutController,
    currentIndex: Int,
    store: GymStore,
    onAddExercise: () -> Unit,
    onDismiss: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val storeState by store.state.collectAsState()
    val exerciseNameById = storeState.snapshot.exercises.associate { it.id to it.name }
    val currentItem = workout.exercises.getOrNull(currentIndex)
    val inSuperset = controller.supersetPartnerIndices(currentIndex).size >= 2

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.workout_superset_title)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                val hasOtherExercise = workout.exercises.size >= 2
                Text(
                    stringResource(
                        if (hasOtherExercise) R.string.workout_superset_hint
                        else R.string.workout_superset_needs_two
                    )
                )
                if (!hasOtherExercise) {
                    FilledTonalButton(onClick = onAddExercise, modifier = Modifier.fillMaxWidth()) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.plans_add_exercise))
                    }
                }
                if (inSuperset) {
                    OutlinedButton(
                        onClick = {
                            controller.splitSuperset(currentIndex)
                            onDismiss()
                        },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(Icons.Filled.LinkOff, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.workout_superset_split))
                    }
                }
                workout.exercises.forEachIndexed { idx, ex ->
                    val isPartner =
                        ex.supersetGroup != null && ex.supersetGroup == currentItem?.supersetGroup
                    if (idx != currentIndex && !isPartner) {
                        TextButton(
                            onClick = {
                                controller.linkSuperset(currentIndex, idx)
                                onDismiss()
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Icon(Icons.Filled.Link, contentDescription = null)
                            Spacer(Modifier.width(6.dp))
                            Text(
                                text =
                                    "${controller.pillLabel(idx)}. ${exerciseNameById[ex.exerciseId] ?: "—"}",
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_close)) }
        },
    )
}

@Composable
fun FinishWorkoutSheet(
    controller: ActiveWorkoutController,
    onSave: () -> Unit,
    onDiscard: () -> Unit,
    onDismiss: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val elapsedSecs =
        Duration.between(workout.startedAt, controller.now()).seconds.toInt().coerceAtLeast(0)
    var isConfirmingDiscard by remember { mutableStateOf(false) }

    if (isConfirmingDiscard) {
        AlertDialog(
            onDismissRequest = { isConfirmingDiscard = false },
            title = { Text(stringResource(R.string.workout_discard_title)) },
            text = {
                Text(
                    pluralStringResource(
                        R.plurals.workout_discard_message,
                        workout.loggedSetCount,
                        workout.loggedSetCount,
                    )
                )
            },
            confirmButton = {
                TextButton(
                    onClick = onDiscard,
                    colors =
                        ButtonDefaults.textButtonColors(
                            contentColor = MaterialTheme.colorScheme.error
                        ),
                ) {
                    Text(stringResource(R.string.workout_discard_confirm))
                }
            },
            dismissButton = {
                TextButton(onClick = { isConfirmingDiscard = false }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
        return
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.workout_finish_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    stringResource(
                        R.string.workout_finish_sets,
                        workout.completedWorkingSetCount,
                        workout.totalWorkingSetCount,
                    )
                )
                Text(
                    stringResource(
                        R.string.workout_finish_duration,
                        AppFormatting.formatDuration(elapsedSecs),
                    )
                )
                if (!workout.hasLoggedSet) Text(stringResource(R.string.workout_finish_needs_set))
            }
        },
        // Stacked, because the labels do not fit side by side in every language and font size.
        confirmButton = {
            Column(modifier = Modifier.fillMaxWidth()) {
                Button(
                    enabled = workout.hasLoggedSet,
                    onClick = onSave,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                ) {
                    Text(stringResource(R.string.workout_save_button))
                }
                TextButton(
                    onClick = onDismiss,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                ) {
                    Text(stringResource(R.string.workout_continue_button))
                }
                if (workout.canDiscard) {
                    TextButton(
                        onClick = {
                            if (workout.hasLoggedSet) isConfirmingDiscard = true else onDiscard()
                        },
                        colors =
                            ButtonDefaults.textButtonColors(
                                contentColor = MaterialTheme.colorScheme.error
                            ),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    ) {
                        Text(stringResource(R.string.workout_discard_button))
                    }
                }
            }
        },
    )
}
