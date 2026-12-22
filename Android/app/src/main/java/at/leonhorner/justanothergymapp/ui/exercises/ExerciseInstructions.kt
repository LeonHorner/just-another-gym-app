package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.data.AppFormatting

/** Setup and execution of a standard exercise variant. */
@Composable
fun ExerciseInstructionsText(instructions: ExerciseInstructions, modifier: Modifier = Modifier) {
    val isGerman = AppFormatting.isGermanLocale()
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        InstructionBlock(stringResource(R.string.exercises_setup), instructions.setup.text(isGerman))
        InstructionBlock(stringResource(R.string.exercises_execution), instructions.execution.text(isGerman))
    }
}

/** Collapsed by default, so that the variants of an exercise stay easy to compare. */
@Composable
fun ExpandableExerciseInstructions(instructions: ExerciseInstructions) {
    var expanded by rememberSaveable { mutableStateOf(false) }
    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .clickable(
                    onClickLabel = stringResource(if (expanded) R.string.common_collapse else R.string.common_expand),
                    role = Role.Button,
                ) { expanded = !expanded },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = stringResource(R.string.exercises_instructions),
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.weight(1f),
            )
            Icon(
                if (expanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
            )
        }
        if (expanded) {
            ExerciseInstructionsText(instructions)
        }
    }
}

@Composable
private fun InstructionBlock(title: String, text: String) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold))
        Text(text, style = MaterialTheme.typography.bodyMedium)
    }
}
