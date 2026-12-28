package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.expressedIn
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.plateBreakdown
import at.leonhorner.justanothergymapp.core.model.stepFromKilograms
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.training.SetInputProblem
import at.leonhorner.justanothergymapp.training.SetInputRules
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard

/**
 * Solid opaque slide-up numeric/stepper bottom sheet matching iOS `SetInputOverlayView`. Shows
 * "Confirm & check off" only for the next unlogged set ("Done" otherwise).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SetInputBottomSheet(
    row: ActiveSetRow,
    repRange: RepRange,
    variant: Variant?,
    /** Plates for the variant in the gym of the workout. */
    plateSet: PlateSet?,
    darkTheme: Boolean,
    weightUnit: WeightUnit,
    showRIR: Boolean,
    isNextUnlogged: Boolean,
    /** Usual weight of this set in kilograms, to ask before a probably mistyped one is stored. */
    referenceWeight: Double?,
    /** Latest body weight in kilograms, or null when none was logged. */
    bodyWeight: Double?,
    /** Receives the weight in kilograms. */
    onSave: (weight: Double?, reps: Int?, rir: Int?, checkOff: Boolean) -> Unit,
    onDelete: () -> Unit,
    onDismiss: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val kind = variant?.weightKind ?: WeightKind.absolute
    val isBodyweight = kind == WeightKind.bodyweight
    // The sheet works with numbers in the unit of the gym and converts them only when saving.
    val shownVariant = remember(variant, weightUnit) { variant?.expressedIn(weightUnit) }
    val step = shownVariant?.weightStep ?: weightUnit.stepFromKilograms(2.5)
    val storedWeight = remember { row.weight ?: row.suggestedWeight }

    var weightText by remember {
        mutableStateOf(storedWeight?.let { AppFormatting.formatWeightNumber(it, weightUnit) } ?: "")
    }
    var problem by remember { mutableStateOf<SetInputProblem?>(null) }
    var isConfirmingWeight by remember { mutableStateOf(false) }
    var repsText by remember { mutableStateOf((row.reps ?: row.suggestedReps)?.toString() ?: "") }
    var rirText by remember { mutableStateOf(row.rir?.toString() ?: "") }

    val parsedWeight = if (isBodyweight) null else AppFormatting.parseDecimalInput(weightText)
    val parsedKilograms = parsedWeight?.let {
        variant?.toKilograms(it, weightUnit, replacing = storedWeight)
            ?: weightUnit.toKilograms(it, replacing = storedWeight)
    }
    val breakdown =
        remember(variant, parsedKilograms) {
            variant?.machineLoadBreakdown(parsedKilograms)
        }
    val plateBreakdown =
        remember(variant, plateSet, parsedKilograms) {
            plateSet?.let { variant?.plateBreakdown(parsedKilograms, it) }
        }

    val quickWeights =
        remember(variant, row.suggestedWeight) {
            val base =
                (row.suggestedWeight ?: parsedKilograms ?: referenceWeight)?.let(
                    weightUnit::fromKilograms
                )
            SetInputRules.quickWeights(base, step, shownVariant?.availableWeights)
        }

    fun save() {
        onSave(parsedKilograms, repsText.toIntOrNull(), rirText.toIntOrNull(), isNextUnlogged)
        onDismiss()
    }

    /**
     * The buttons change the entered number, so "+" also raises the assistance of an assisted
     * machine.
     */
    fun moveWeight(isUp: Boolean) {
        val current = AppFormatting.parseDecimalInput(weightText) ?: 0.0
        val next =
            if (isUp) {
                WeightMath.nextLoadWeight(
                    current,
                    WeightKind.absolute,
                    step,
                    shownVariant?.availableWeights,
                )
            } else {
                WeightMath.previousLoadWeight(
                    current,
                    WeightKind.absolute,
                    step,
                    shownVariant?.availableWeights,
                )
            }
        weightText = AppFormatting.formatNumber(next ?: current)
        problem = null
    }

    val weightError =
        stringResource(R.string.input_missing_weight).takeIf {
            problem == SetInputProblem.MissingWeight
        }
    val repsError =
        stringResource(R.string.input_missing_reps).takeIf {
            problem == SetInputProblem.MissingReps
        }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp),
    ) {
        Column(
            modifier =
                Modifier.fillMaxWidth()
                    .dismissesKeyboard()
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 28.dp)
        ) {
            // Everything but the button scrolls. With a large font and the keyboard open, the
            // button stays whole and the entered field has room for its label.
            Column(
                Modifier.weight(1f, fill = false)
                    .verticalScroll(rememberScrollState())
                    .padding(bottom = 16.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = stringResource(R.string.input_sheet_title),
                        style =
                            MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = {
                            onDelete()
                            onDismiss()
                        }
                    ) {
                        Icon(
                            Icons.Filled.Delete,
                            contentDescription = stringResource(R.string.workout_delete_set),
                            tint = MaterialTheme.colorScheme.error,
                        )
                    }
                }

                Column(
                    modifier =
                        Modifier.padding(top = with(LocalDensity.current) { LabelSpace.toDp() }),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    if (!isBodyweight) {
                        InputRow(error = weightError) {
                            GymOutlinedButton(
                                onClick = { moveWeight(isUp = false) },
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.height(52.dp),
                            ) {
                                Text("−", style = MaterialTheme.typography.titleLarge)
                            }

                            NumberField(
                                value = weightText,
                                onValueChange = {
                                    weightText = it.filter { ch ->
                                        ch.isDigit() || ch == ',' || ch == '.'
                                    }
                                    problem = null
                                },
                                label =
                                    "${AppFormatting.weightKindLabel(kind, isGerman)} (${weightUnit.rawValue})",
                                keyboardType = KeyboardType.Decimal,
                                error = weightError,
                                modifier = Modifier.weight(1f),
                            )

                            GymOutlinedButton(
                                onClick = { moveWeight(isUp = true) },
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.height(52.dp),
                            ) {
                                Text("+", style = MaterialTheme.typography.titleLarge)
                            }
                        }

                        if (plateBreakdown != null) {
                            PlateBreakdownText(plateBreakdown, kind, weightUnit, darkTheme)
                        } else
                            breakdown?.let {
                                Text(
                                    text =
                                        AppFormatting.formatMachineLoadCue(
                                            it,
                                            weightUnit,
                                            isGerman,
                                        ),
                                    style = MaterialTheme.typography.labelLarge,
                                    color = MaterialTheme.colorScheme.primary,
                                )
                            }

                        if (quickWeights.isNotEmpty()) {
                            Row(
                                modifier =
                                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                quickWeights.forEach { w ->
                                    GymFilterChip(
                                        selected =
                                            parsedWeight != null &&
                                                WeightMath.areEqual(parsedWeight, w),
                                        onClick = {
                                            weightText = AppFormatting.formatNumber(w)
                                            problem = null
                                        },
                                        label = {
                                            Text(
                                                AppFormatting.formatSignedWeightCell(
                                                    weightUnit.toKilograms(w),
                                                    kind,
                                                    weightUnit,
                                                )
                                            )
                                        },
                                    )
                                }
                            }
                        }
                    }

                    bodyWeight?.let { body ->
                        val total =
                            BodyWeightLog.totalLoad(kind, parsedKilograms, body) ?: return@let
                        Text(
                            text =
                                stringResource(
                                    if (isBodyweight) R.string.body_weight_own
                                    else R.string.body_weight_total,
                                    AppFormatting.formatTotalLoad(total, weightUnit),
                                ),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }

                    // Reps stepper
                    InputRow(error = repsError) {
                        GymOutlinedButton(
                            onClick = {
                                val current = repsText.toIntOrNull() ?: 1
                                repsText = (current - 1).coerceAtLeast(0).toString()
                            },
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.height(52.dp),
                        ) {
                            Text("−", style = MaterialTheme.typography.titleLarge)
                        }

                        NumberField(
                            value = repsText,
                            onValueChange = {
                                repsText = it.filter { ch -> ch.isDigit() }.take(3)
                                problem = null
                            },
                            label = stringResource(R.string.workout_reps),
                            keyboardType = KeyboardType.Number,
                            error = repsError,
                            modifier = Modifier.weight(1f),
                        )

                        GymOutlinedButton(
                            onClick = {
                                val current = repsText.toIntOrNull() ?: 0
                                repsText = (current + 1).toString()
                                problem = null
                            },
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.height(52.dp),
                        ) {
                            Text("+", style = MaterialTheme.typography.titleLarge)
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        SetInputRules.quickReps(row.type, repRange).forEach { reps ->
                            GymFilterChip(
                                selected = repsText.toIntOrNull() == reps,
                                onClick = {
                                    repsText = reps.toString()
                                    problem = null
                                },
                                label = { Text(reps.toString()) },
                            )
                        }
                    }

                    if (showRIR) {
                        NumberField(
                            value = rirText,
                            onValueChange = { rirText = it.filter { ch -> ch.isDigit() }.take(2) },
                            label = "RIR",
                            keyboardType = KeyboardType.Number,
                            error = null,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }

            Spacer(Modifier.height(12.dp))
            Button(
                onClick = {
                    // Values of a later set may stay incomplete, those of a logged one may not.
                    val isLogging = isNextUnlogged || row.isCompleted
                    problem =
                        if (isLogging)
                            SetInputRules.problem(parsedWeight, repsText.toIntOrNull(), kind)
                        else null
                    when {
                        problem != null -> Unit
                        parsedKilograms != null &&
                            WeightMath.isUnusuallyHigh(parsedKilograms, referenceWeight) ->
                            isConfirmingWeight = true
                        else -> save()
                    }
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            ) {
                Text(
                    stringResource(
                        if (isNextUnlogged) R.string.input_confirm_check_off
                        else R.string.common_done
                    ),
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
    }

    if (isConfirmingWeight && parsedKilograms != null) {
        AlertDialog(
            onDismissRequest = { isConfirmingWeight = false },
            title = {
                Text(
                    stringResource(
                        R.string.input_unusual_title,
                        AppFormatting.formatWeight(parsedKilograms, kind, weightUnit),
                    )
                )
            },
            text = { Text(stringResource(R.string.input_unusual_message)) },
            confirmButton = {
                TextButton(onClick = ::save) {
                    Text(stringResource(R.string.input_unusual_confirm))
                }
            },
            dismissButton = {
                TextButton(onClick = { isConfirmingWeight = false }) {
                    Text(stringResource(R.string.input_unusual_correct))
                }
            },
        )
    }
}

/** Height by which a label of two lines rises above its field. It grows with the font. */
private val LabelSpace = 12.sp

/**
 * A number input between its buttons. The message has the full width below them, because between
 * the buttons it needs so many lines with a large font that a small phone cannot show it whole.
 */
@Composable
private fun InputRow(error: String?, content: @Composable RowScope.() -> Unit) {
    // The input with the problem may be scrolled out of view.
    val bringIntoView = remember { BringIntoViewRequester() }
    var size by remember { mutableStateOf(IntSize.Zero) }
    // A label of two lines rises above its field, so it has to be asked for as well.
    val labelSpace = with(LocalDensity.current) { LabelSpace.toPx() }
    // The message changes the size, so the request is repeated with the new one.
    LaunchedEffect(error, size) {
        if (error != null) {
            bringIntoView.bringIntoView(
                Rect(0f, -labelSpace, size.width.toFloat(), size.height.toFloat())
            )
        }
    }
    Column(
        modifier = Modifier.bringIntoViewRequester(bringIntoView).onSizeChanged { size = it },
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            content = content,
        )
        if (error != null) {
            Text(
                text = error,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.error,
            )
        }
    }
}

/** Number input that selects its value when tapped, so that typing replaces it. */
@Composable
private fun NumberField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    keyboardType: KeyboardType,
    error: String?,
    modifier: Modifier,
) {
    var selection by remember { mutableStateOf(TextRange(value.length)) }
    var isFocused by remember { mutableStateOf(false) }
    // The tap that focuses the field also places the cursor, so the selection has to follow it.
    LaunchedEffect(isFocused) { if (isFocused) selection = TextRange(0, value.length) }
    OutlinedTextField(
        value =
            TextFieldValue(
                value,
                TextRange(
                    selection.start.coerceAtMost(value.length),
                    selection.end.coerceAtMost(value.length),
                ),
            ),
        onValueChange = {
            selection = it.selection
            if (it.text != value) onValueChange(it.text)
        },
        label = { Text(label) },
        isError = error != null,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        singleLine = true,
        modifier =
            modifier
                .onFocusChanged { isFocused = it.isFocused }
                // The message is not part of the field, so a screen reader gets it from here.
                .semantics { if (error != null) error(error) },
    )
}
