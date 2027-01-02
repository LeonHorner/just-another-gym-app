package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.variantOptions
import at.leonhorner.justanothergymapp.training.SessionEditing
import at.leonhorner.justanothergymapp.training.trainingDayName
import at.leonhorner.justanothergymapp.ui.components.DiscardChangesDialog
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.VariantPickerSheet
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Name of the planned workout or plan day, or a neutral title for free workouts and deleted plans.
 */
@Composable
fun workoutTitle(session: WorkoutSession, snapshot: GymDataSnapshot): String =
    when {
        session.name != null -> session.name.orEmpty()
        session.isFreeWorkout -> stringResource(R.string.session_free_title)
        else -> snapshot.trainingDayName(session) ?: stringResource(R.string.session_generic_title)
    }

/** Shows a logged workout read-only. Changing and deleting require the explicit edit mode. */
@Composable
fun SessionDetailSheet(
    store: GymStore,
    session: WorkoutSession,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    var editing by remember(session.id) { mutableStateOf(SessionEditing(session)) }
    var showDeleteConfirmation by remember { mutableStateOf(false) }
    var showAddExercise by remember { mutableStateOf(false) }
    var showDiscardConfirmation by remember { mutableStateOf(false) }
    // Kept while the workout is open, so that the card can confirm the updated plan.
    var planUpdate by remember(session.id) { mutableStateOf(store.planUpdate(session)) }
    val variantById = state.snapshot.variants.associateBy { it.id }
    val exerciseById = state.snapshot.exercises.associateBy { it.id }
    val weightUnit = state.snapshot.weightUnitForGym(session.gymId)

    fun goBack() =
        when {
            !editing.isEditing -> onDismiss()
            editing.hasChanges -> showDiscardConfirmation = true
            else -> editing = editing.cancel()
        }

    GymFullScreenSheet(
        title =
            if (editing.isEditing) stringResource(R.string.common_edit)
            else workoutTitle(editing.session, state.snapshot),
        onDismiss = onDismiss,
        onBack = ::goBack,
        showClose = !editing.isEditing,
        actions = {
            if (editing.isEditing) {
                TextButton(onClick = ::goBack) {
                    Text(stringResource(R.string.common_cancel))
                }
                TextButton(
                    onClick = {
                        val hasChanges = editing.hasChanges
                        editing = editing.commit()
                        if (hasChanges) {
                            store.saveSession(editing.session)
                            planUpdate = null
                        }
                    }
                ) {
                    Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
                }
            } else {
                TextButton(onClick = { editing = editing.begin() }) {
                    Text(stringResource(R.string.common_edit))
                }
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item { SessionDetails(editing.session, state.snapshot) }
            planUpdate
                ?.takeUnless { editing.isEditing }
                ?.let { update ->
                    item { PlanUpdateCard(update, editing.session.startedAt, store) }
                }
            itemsIndexed(editing.session.exercises) { index, entry ->
                val variant = variantById[entry.variantId]
                GymSectionCard(header = variant?.let { exerciseById[it.exerciseId]?.name } ?: "—") {
                    if (editing.isEditing) {
                        EditableExercise(entry, weightUnit) { changed ->
                            editing = editing.update { current ->
                                current.copy(
                                    exercises =
                                        current.exercises.toMutableList().apply {
                                            this[index] = changed
                                        }
                                )
                            }
                        }
                    } else {
                        ReadOnlyExercise(
                            entry,
                            variant?.weightKind ?: WeightKind.absolute,
                            weightUnit,
                        )
                    }
                }
            }
            if (editing.isEditing) {
                item {
                    FilledTonalButton(
                        onClick = { showAddExercise = true },
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Text(
                            stringResource(R.string.plans_add_exercise),
                            modifier = Modifier.padding(start = 6.dp),
                        )
                    }
                }
                item {
                    TextButton(
                        onClick = { showDeleteConfirmation = true },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(
                            Icons.Filled.Delete,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.error,
                        )
                        Text(
                            text = stringResource(R.string.session_delete_button),
                            color = MaterialTheme.colorScheme.error,
                            modifier = Modifier.padding(start = 6.dp),
                        )
                    }
                }
            }
        }
    }

    if (showAddExercise) {
        VariantPickerSheet(
            title = stringResource(R.string.plans_add_exercise),
            options =
                state.snapshot.variantOptions(
                    state.snapshot.variants,
                    AppFormatting.isGermanLocale(),
                ),
            onPick = {
                editing = editing.addExercise(it, state.snapshot.sessions)
                showAddExercise = false
            },
            onDismiss = { showAddExercise = false },
        )
    }

    if (showDeleteConfirmation) {
        GymConfirmDialog(
            title = stringResource(R.string.session_delete_title),
            message = stringResource(R.string.session_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteSession(session.id)
                onDismiss()
            },
            onDismiss = { showDeleteConfirmation = false },
        )
    }

    if (showDiscardConfirmation) {
        DiscardChangesDialog(
            onDiscard = {
                showDiscardConfirmation = false
                editing = editing.cancel()
            },
            onKeep = { showDiscardConfirmation = false },
        )
    }
}

@Composable
private fun SessionDetails(session: WorkoutSession, snapshot: GymDataSnapshot) {
    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withZone(ZoneId.systemDefault())
    }
    GymSectionCard {
        Text(dateFormatter.format(session.startedAt), style = MaterialTheme.typography.titleSmall)
        val details =
            listOfNotNull(
                AppFormatting.formatDuration(session.durationSeconds),
                snapshot.gyms.firstOrNull { it.id == session.gymId }?.name,
            )
        Text(
            text = details.joinToString(" · "),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ReadOnlyExercise(entry: SessionExercise, kind: WeightKind, unit: WeightUnit) {
    entry.sets.forEachIndexed { index, set ->
        val title =
            if (set.type == SetType.warmUp) {
                stringResource(R.string.workout_warmup)
            } else {
                "${stringResource(R.string.workout_add_set)} ${workingOrdinal(entry.sets, index)}"
            }
        // The value moves below the title when large fonts leave no room beside it.
        FlowRow(
            modifier =
                Modifier.fillMaxWidth().padding(vertical = 6.dp).semantics(
                    mergeDescendants = true
                ) {},
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                title,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text =
                    listOfNotNull(
                            AppFormatting.formatLoggedSet(set, kind, unit),
                            set.rir?.let { "RIR $it" },
                        )
                        .joinToString(" · "),
                style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium),
            )
        }
    }
    val note = entry.note
    if (!note.isNullOrBlank()) {
        Text(
            text = "${stringResource(R.string.workout_note_button)}: $note",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 6.dp),
        )
    }
}

@Composable
private fun EditableExercise(
    entry: SessionExercise,
    unit: WeightUnit,
    onChange: (SessionExercise) -> Unit,
) {
    fun changeSet(index: Int, set: WorkoutSet) =
        onChange(entry.copy(sets = entry.sets.toMutableList().apply { this[index] = set }))

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        entry.sets.forEachIndexed { index, set ->
            // Fields keep the typed text, so they start fresh when a set is added or deleted.
            key(entry.sets.size, index) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    val isWarmUp = set.type == SetType.warmUp
                    val shownWeight = remember { set.weight }
                    GymFilterChip(
                        selected = isWarmUp,
                        onClick = {
                            changeSet(
                                index,
                                set.copy(type = if (isWarmUp) SetType.working else SetType.warmUp),
                            )
                        },
                        label = {
                            Text(if (isWarmUp) "W" else "${workingOrdinal(entry.sets, index)}")
                        },
                    )
                    NumberField(
                        initialText =
                            shownWeight?.let { AppFormatting.formatWeightNumber(it, unit) } ?: "",
                        label = unit.rawValue,
                        keyboardType = KeyboardType.Decimal,
                        onTextChange = { text ->
                            val weight =
                                AppFormatting.parseDecimalInput(text)?.let {
                                    unit.toKilograms(it, replacing = shownWeight)
                                }
                            changeSet(index, set.copy(weight = weight))
                        },
                        modifier = Modifier.weight(1f),
                    )
                    NumberField(
                        initialText = set.reps?.toString() ?: "",
                        label = stringResource(R.string.workout_reps),
                        keyboardType = KeyboardType.Number,
                        onTextChange = {
                            changeSet(index, set.copy(reps = it.trim().toIntOrNull()))
                        },
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = {
                            onChange(
                                entry.copy(sets = entry.sets.filterIndexed { i, _ -> i != index })
                            )
                        }
                    ) {
                        Icon(
                            Icons.Filled.Delete,
                            contentDescription = stringResource(R.string.workout_delete_set),
                            tint = MaterialTheme.colorScheme.error,
                        )
                    }
                }
            }
        }
        GymOutlinedButton(
            onClick = {
                val last = entry.sets.lastOrNull()
                onChange(
                    entry.copy(
                        sets =
                            entry.sets +
                                WorkoutSet(
                                    SetType.working,
                                    weight = last?.weight,
                                    reps = last?.reps,
                                )
                    )
                )
            },
            modifier = Modifier.fillMaxWidth(),
        ) {
            Icon(Icons.Filled.Add, contentDescription = null)
            Text(stringResource(R.string.workout_add_set))
        }
        OutlinedTextField(
            value = entry.note.orEmpty(),
            onValueChange = { onChange(entry.copy(note = it.ifBlank { null })) },
            label = { Text(stringResource(R.string.workout_note_button)) },
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

/** Keeps the typed text, because "82," on the way to "82,5" is not a number yet. */
@Composable
private fun NumberField(
    initialText: String,
    label: String,
    keyboardType: KeyboardType,
    onTextChange: (String) -> Unit,
    modifier: Modifier,
) {
    var text by remember { mutableStateOf(initialText) }
    OutlinedTextField(
        value = text,
        onValueChange = {
            text = it
            onTextChange(it)
        },
        label = { Text(label) },
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        singleLine = true,
        modifier = modifier,
    )
}

private fun workingOrdinal(sets: List<WorkoutSet>, index: Int): Int =
    sets.take(index + 1).count { it.type == SetType.working }
