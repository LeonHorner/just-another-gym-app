package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard

/**
 * Solid opaque slide-up numeric/stepper bottom sheet matching iOS `SetInputOverlayView`.
 * Shows "Confirm & check off" only for the next unlogged set ("Done" otherwise).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SetInputBottomSheet(
    row: ActiveSetRow,
    variant: Variant?,
    weightUnit: WeightUnit,
    showRIR: Boolean,
    isNextUnlogged: Boolean,
    onSave: (weight: Double?, reps: Int?, rir: Int?, checkOff: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val kind = variant?.weightKind ?: WeightKind.absolute
    val isBodyweight = kind == WeightKind.bodyweight
    val step = variant?.weightStep ?: 2.5

    var weightText by remember {
        mutableStateOf((row.weight ?: row.suggestedWeight)?.let { AppFormatting.formatNumber(it) } ?: "")
    }
    var repsText by remember { mutableStateOf((row.reps ?: row.suggestedReps)?.toString() ?: "") }
    var rirText by remember { mutableStateOf(row.rir?.toString() ?: "") }

    val parsedWeight = if (isBodyweight) null else AppFormatting.parseDecimalInput(weightText)
    val breakdown = remember(variant, parsedWeight) {
        variant?.machineLoadBreakdown(parsedWeight)
    }

    val quickWeights = remember(variant, row.suggestedWeight) {
        val base = row.suggestedWeight ?: parsedWeight ?: 0.0
        val discrete = variant?.normalizedAvailableWeights
        if (!discrete.isNullOrEmpty()) {
            discrete.take(6)
        } else {
            (-2..2).map { offset -> WeightMath.normalized((base + offset * step).coerceAtLeast(0.0)) }.distinct()
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .dismissesKeyboard()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = stringResource(R.string.input_sheet_title),
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
            )

            if (!isBodyweight) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    OutlinedButton(
                        onClick = {
                            val current = AppFormatting.parseDecimalInput(weightText) ?: 0.0
                            val next = WeightMath.previousLoadWeight(current, kind, step, variant?.availableWeights) ?: current
                            weightText = AppFormatting.formatNumber(next)
                        },
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.height(52.dp),
                    ) { Text("−", style = MaterialTheme.typography.titleLarge) }

                    OutlinedTextField(
                        value = weightText,
                        onValueChange = { weightText = it },
                        label = { Text("${AppFormatting.weightKindLabel(kind, isGerman)} (${weightUnit.rawValue})") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.weight(1f),
                    )

                    OutlinedButton(
                        onClick = {
                            val current = AppFormatting.parseDecimalInput(weightText) ?: 0.0
                            val next = WeightMath.nextLoadWeight(current, kind, step, variant?.availableWeights) ?: current
                            weightText = AppFormatting.formatNumber(next)
                        },
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.height(52.dp),
                    ) { Text("+", style = MaterialTheme.typography.titleLarge) }
                }

                breakdown?.let {
                    Text(
                        text = AppFormatting.formatMachineLoadCue(it, weightUnit, isGerman),
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }

                if (quickWeights.isNotEmpty()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        quickWeights.forEach { w ->
                            FilterChip(
                                selected = parsedWeight != null && WeightMath.areEqual(parsedWeight, w),
                                onClick = { weightText = AppFormatting.formatNumber(w) },
                                label = { Text(AppFormatting.formatSignedWeightCell(w, kind)) },
                            )
                        }
                    }
                }
            }

            // Reps stepper
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedButton(
                    onClick = {
                        val current = repsText.toIntOrNull() ?: 1
                        repsText = (current - 1).coerceAtLeast(0).toString()
                    },
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.height(52.dp),
                ) { Text("−", style = MaterialTheme.typography.titleLarge) }

                OutlinedTextField(
                    value = repsText,
                    onValueChange = { repsText = it.filter { ch -> ch.isDigit() } },
                    label = { Text(stringResource(R.string.workout_reps)) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    modifier = Modifier.weight(1f),
                )

                OutlinedButton(
                    onClick = {
                        val current = repsText.toIntOrNull() ?: 0
                        repsText = (current + 1).toString()
                    },
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.height(52.dp),
                ) { Text("+", style = MaterialTheme.typography.titleLarge) }
            }

            if (showRIR) {
                OutlinedTextField(
                    value = rirText,
                    onValueChange = { rirText = it.filter { ch -> ch.isDigit() }.take(2) },
                    label = { Text("RIR") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }

            Spacer(Modifier.height(4.dp))
            Button(
                onClick = {
                    val w = if (isBodyweight) null else AppFormatting.parseDecimalInput(weightText)
                    val r = repsText.toIntOrNull()
                    val rir = rirText.toIntOrNull()
                    onSave(w, r, rir, isNextUnlogged)
                    onDismiss()
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp),
            ) {
                Text(
                    stringResource(
                        if (isNextUnlogged) R.string.input_confirm_check_off else R.string.common_done,
                    ),
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
    }
}
