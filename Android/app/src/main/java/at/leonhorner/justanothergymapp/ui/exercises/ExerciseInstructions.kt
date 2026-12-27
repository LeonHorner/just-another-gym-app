package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymPickerRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard

/** Setup and execution of a variant. A part without text is left out. */
@Composable
fun ExerciseInstructionsText(instructions: ExerciseInstructions, modifier: Modifier = Modifier) {
    val isGerman = AppFormatting.isGermanLocale()
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        InstructionBlock(
            stringResource(R.string.exercises_setup),
            instructions.setup.text(isGerman),
        )
        InstructionBlock(
            stringResource(R.string.exercises_execution),
            instructions.execution.text(isGerman),
        )
    }
}

/**
 * Instructions of one of [variants], chosen from a menu if there are several, and the way to change
 * them.
 */
@Composable
fun ExerciseInstructionsCard(
    store: GymStore,
    variants: List<Variant>,
    onEdit: (Variant) -> Unit,
) {
    val state by store.state.collectAsState()
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    val variant =
        variants.firstOrNull { it.id.toString() == selectedId } ?: variants.firstOrNull() ?: return
    val instructions = store.instructions(variant)
    val isOwn = variant.setup != null || variant.execution != null

    GymSectionCard(
        header = stringResource(R.string.exercises_instructions),
        contentPadding = PaddingValues(0.dp),
    ) {
        if (variants.size > 1) {
            GymPickerRow(
                label = stringResource(R.string.exercises_variant),
                options = variants,
                selected = variant,
                name = { state.snapshot.distinctVariantName(it, variants) },
                onSelect = { selectedId = it.id.toString() },
            )
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        }
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                text =
                    stringResource(
                        when {
                            instructions == null -> R.string.exercises_instructions_none
                            isOwn -> R.string.exercises_instructions_own
                            else -> R.string.exercises_instructions_default
                        }
                    ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            instructions?.let { ExerciseInstructionsText(it) }
        }
        GymListRow(
            title = stringResource(R.string.exercises_instructions_edit),
            titleColor = MaterialTheme.colorScheme.primary,
            onClick = { onEdit(variant) },
        )
    }
}

/**
 * Fields for the user's own texts. `null` stands for the [standard] text, which is shown until it
 * is changed.
 */
@Composable
fun InstructionFields(
    standard: ExerciseInstructions?,
    setup: String?,
    execution: String?,
    onChange: (setup: String?, execution: String?) -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    OutlinedTextField(
        value = setup ?: standard?.setup?.text(isGerman).orEmpty(),
        onValueChange = { onChange(it, execution) },
        label = { Text(stringResource(R.string.exercises_setup)) },
        minLines = 2,
        modifier = Modifier.fillMaxWidth(),
    )
    Spacer(Modifier.height(8.dp))
    OutlinedTextField(
        value = execution ?: standard?.execution?.text(isGerman).orEmpty(),
        onValueChange = { onChange(setup, it) },
        label = { Text(stringResource(R.string.exercises_execution)) },
        minLines = 2,
        modifier = Modifier.fillMaxWidth(),
    )
    Text(
        text =
            stringResource(
                if (standard == null) R.string.variants_instructions_hint
                else R.string.variants_instructions_standard_hint
            ),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 6.dp),
    )
    if (standard != null && (setup != null || execution != null)) {
        TextButton(onClick = { onChange(null, null) }) {
            Text(stringResource(R.string.variants_instructions_reset))
        }
    }
}

@Composable
private fun InstructionBlock(title: String, text: String) {
    if (text.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(
            title,
            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
            modifier = Modifier.semantics { heading() },
        )
        val steps = ExerciseInstructions.steps(text)
        steps.forEachIndexed { index, step ->
            Row(
                modifier = Modifier.semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (steps.size > 1) {
                    Text(
                        text = "${index + 1}.",
                        style =
                            MaterialTheme.typography.bodyMedium.copy(
                                fontWeight = FontWeight.SemiBold
                            ),
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
                Text(step, style = MaterialTheme.typography.bodyMedium)
            }
        }
    }
}
