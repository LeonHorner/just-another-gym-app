package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.lastTrained
import at.leonhorner.justanothergymapp.core.model.mergeCandidates
import at.leonhorner.justanothergymapp.core.model.mergingVariants
import at.leonhorner.justanothergymapp.core.model.workoutCount
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import java.util.UUID

/** Whether a workout is running. Its exercises refer to variants, which must not disappear. */
val LocalIsWorkoutRunning = compositionLocalOf { false }

/** Combines variants that stand for the same machine, which leaves one variant with one history. */
@Composable
fun MergeVariantsSheet(store: GymStore, exerciseId: UUID, onDismiss: () -> Unit) {
    val state by store.state.collectAsState()
    val snapshot = state.snapshot
    val isWorkoutRunning = LocalIsWorkoutRunning.current
    var selectedIds by remember { mutableStateOf(emptySet<UUID>()) }
    var name by remember { mutableStateOf("") }
    // Variant whose weights and settings stay, or null for the one trained last.
    var chosenKeptId by remember { mutableStateOf<UUID?>(null) }
    var showConfirmation by remember { mutableStateOf(false) }

    val candidates = snapshot.mergeCandidates(exerciseId)
    val selected = candidates.filter { it.id in selectedIds }
    val kept = selected.firstOrNull { it.id == chosenKeptId } ?: snapshot.lastTrained(selected)
    val preview = kept?.let { variant ->
        snapshot.mergingVariants(selectedIds, variant.id)?.variants?.first {
            it.id == variant.id
        }
    }

    GymFullScreenSheet(
        title = stringResource(R.string.merge_title),
        onDismiss = onDismiss,
        closeLabel = stringResource(R.string.common_cancel),
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (isWorkoutRunning) {
                item { Text(stringResource(R.string.merge_workout_running)) }
            }
            item {
                GymSectionCard(
                    header = stringResource(R.string.merge_question),
                    footer = stringResource(R.string.merge_hint),
                ) {
                    candidates.forEach { variant ->
                        CandidateRow(
                            snapshot = snapshot,
                            variant = variant,
                            isSelected = variant.id in selectedIds,
                            isEnabled = selected.all { it.weightKind == variant.weightKind },
                            onSelect = {
                                selectedIds =
                                    if (it) selectedIds + variant.id else selectedIds - variant.id
                            },
                        )
                    }
                }
            }
            item {
                GymSectionCard(header = stringResource(R.string.merge_result)) {
                    if (kept == null || preview == null) {
                        Text(stringResource(R.string.merge_select_more))
                    } else {
                        OutlinedTextField(
                            value = name,
                            onValueChange = { name = it },
                            label = { Text(stringResource(R.string.variants_name_label)) },
                            placeholder = {
                                Text(
                                    preview.name
                                        ?: stringResource(R.string.variants_name_placeholder)
                                )
                            },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
                        )
                        KeptVariantMenu(snapshot, selected, kept) { chosenKeptId = it }
                        Text(
                            "${snapshot.availabilityName(preview)} · " +
                                workoutCountText(snapshot.workoutCount(selectedIds)),
                            modifier = Modifier.padding(top = 8.dp),
                        )
                    }
                }
            }
            item {
                Button(
                    onClick = { showConfirmation = true },
                    enabled = preview != null && !isWorkoutRunning,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(stringResource(R.string.merge_action), fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }

    if (showConfirmation && kept != null) {
        GymConfirmDialog(
            title = stringResource(R.string.merge_confirm_title),
            message = stringResource(R.string.merge_confirm_message),
            confirmLabel = stringResource(R.string.merge_action),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                showConfirmation = false
                if (store.mergeVariants(selectedIds, kept.id, name)) onDismiss()
            },
            onDismiss = { showConfirmation = false },
        )
    }
}

@Composable
private fun CandidateRow(
    snapshot: GymDataSnapshot,
    variant: Variant,
    isSelected: Boolean,
    isEnabled: Boolean,
    onSelect: (Boolean) -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier =
            Modifier.fillMaxWidth()
                .toggleable(
                    value = isSelected,
                    enabled = isEnabled,
                    role = Role.Checkbox,
                    onValueChange = onSelect,
                )
                .heightIn(min = 56.dp)
                .padding(vertical = 6.dp),
    ) {
        Checkbox(checked = isSelected, onCheckedChange = null, enabled = isEnabled)
        Column(modifier = Modifier.weight(1f)) {
            Text(
                AppFormatting.variantDescription(variant, isGerman),
                fontWeight = FontWeight.Medium,
            )
            Text(
                listOf(
                        snapshot.availabilityName(variant),
                        AppFormatting.weightKindLabel(variant.weightKind, isGerman),
                        workoutCountText(snapshot.workoutCount(setOf(variant.id))),
                    )
                    .joinToString(" · "),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun KeptVariantMenu(
    snapshot: GymDataSnapshot,
    selected: List<Variant>,
    kept: Variant,
    onChoose: (UUID) -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        GymOutlinedButton(onClick = { isOpen = true }, modifier = Modifier.fillMaxWidth()) {
            Text(
                stringResource(
                    R.string.merge_values_of,
                    snapshot.distinctVariantName(kept, selected),
                )
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            selected.forEach { variant ->
                DropdownMenuItem(
                    text = { Text(snapshot.distinctVariantName(variant, selected)) },
                    onClick = {
                        isOpen = false
                        onChoose(variant.id)
                    },
                )
            }
        }
    }
}

@Composable
private fun workoutCountText(count: Int): String =
    pluralStringResource(R.plurals.calendar_workout_count, count, count)
