package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ModalBottomSheetProperties
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.BodyWeightForm
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.DiscardChangesDialog
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/**
 * Logs a body weight, or changes or deletes [entry]. A new one starts with the latest weight, on
 * [day] or now.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BodyWeightEditorSheet(
    store: GymStore,
    entry: BodyWeightEntry?,
    onDismiss: () -> Unit,
    day: LocalDate? = null,
) {
    val unit = remember { store.state.value.weightUnit }
    val initialForm = remember {
        val latest = BodyWeightLog.latest(store.state.value.snapshot.bodyWeights)
        val start = BodyWeightForm.start(entry, latest, unit, now = store.now())
        if (day == null) start else start.on(day, now = store.now())
    }
    var form by remember { mutableStateOf(initialForm) }
    var showsError by remember { mutableStateOf(false) }
    var showsDatePicker by remember { mutableStateOf(false) }
    var asksToDelete by remember { mutableStateOf(false) }
    var asksToDiscard by remember { mutableStateOf(false) }
    // Also asked when the sheet is swiped down, so that changes are not lost by accident.
    val mayClose = {
        if (form != initialForm) asksToDiscard = true
        form == initialForm
    }
    val change = { next: BodyWeightForm ->
        form = next
        showsError = false
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState =
            rememberModalBottomSheetState(
                skipPartiallyExpanded = true,
                confirmValueChange = { it != SheetValue.Hidden || mayClose() },
            ),
        // Going back would close the sheet without asking the sheet state.
        properties = ModalBottomSheetProperties(shouldDismissOnBackPress = false),
    ) {
        BackHandler { if (mayClose()) onDismiss() }
        Column(
            modifier =
                Modifier.fillMaxWidth()
                    .dismissesKeyboard()
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                text =
                    stringResource(
                        if (entry == null) R.string.body_weight_add else R.string.body_weight_edit
                    ),
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.semantics { heading() },
            )
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                val weightLabel = stringResource(R.string.body_weight_weight)
                FilledTonalIconButton(
                    onClick = { change(form.moved(-1)) },
                    modifier = Modifier.size(52.dp),
                ) {
                    Icon(
                        Icons.Filled.Remove,
                        contentDescription = stringResource(R.string.common_decrease, weightLabel),
                    )
                }
                OutlinedTextField(
                    value = form.weightText,
                    onValueChange = { text ->
                        change(form.copy(weightText = text.filter { it.isDigit() || it in ",." }))
                    },
                    label = { Text("$weightLabel (${unit.rawValue})") },
                    isError = showsError,
                    supportingText =
                        if (showsError) {
                            {
                                val range = BodyWeightEntry.VALID_WEIGHTS
                                Text(
                                    stringResource(
                                        R.string.body_weight_invalid,
                                        AppFormatting.formatWeight(range.start, unit = unit),
                                        AppFormatting.formatWeight(range.endInclusive, unit = unit),
                                    )
                                )
                            }
                        } else {
                            null
                        },
                    textStyle =
                        MaterialTheme.typography.headlineMedium.copy(
                            fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center,
                        ),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.weight(1f),
                )
                FilledTonalIconButton(
                    onClick = { change(form.moved(1)) },
                    modifier = Modifier.size(52.dp),
                ) {
                    Icon(
                        Icons.Filled.Add,
                        contentDescription = stringResource(R.string.common_increase, weightLabel),
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.body_weight_date),
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = { showsDatePicker = true }) {
                    Icon(
                        Icons.Filled.CalendarMonth,
                        contentDescription = null,
                        modifier = Modifier.padding(end = 6.dp),
                    )
                    Text(bodyWeightDay(form.measuredAt, store.now()))
                }
            }
            Button(
                onClick = {
                    val saved = form.entry()
                    if (saved == null) {
                        showsError = true
                    } else {
                        if (
                            entry == null ||
                                saved.weight != entry.weight ||
                                saved.measuredAt != entry.measuredAt
                        ) {
                            store.saveBodyWeight(saved)
                            // A changed entry from Health Connect becomes a new one of this app.
                            if (entry != null && entry.id != saved.id)
                                store.deleteBodyWeight(entry.id)
                        }
                        onDismiss()
                    }
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            ) {
                Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
            }
            if (entry != null) {
                TextButton(
                    onClick = { asksToDelete = true },
                    colors =
                        ButtonDefaults.textButtonColors(
                            contentColor = MaterialTheme.colorScheme.error
                        ),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(stringResource(R.string.body_weight_delete))
                }
            }
        }
    }

    if (showsDatePicker) {
        MeasuredDayDialog(
            selected = form.measuredAt.atZone(ZoneId.systemDefault()).toLocalDate(),
            today = store.now().atZone(ZoneId.systemDefault()).toLocalDate(),
            onSelect = {
                change(form.on(it, now = store.now()))
                showsDatePicker = false
            },
            onDismiss = { showsDatePicker = false },
        )
    }
    if (asksToDiscard) {
        DiscardChangesDialog(onDiscard = onDismiss, onKeep = { asksToDiscard = false })
    }
    if (asksToDelete && entry != null) {
        GymConfirmDialog(
            title = stringResource(R.string.body_weight_delete),
            message =
                stringResource(
                    R.string.body_weight_delete_message,
                    bodyWeightDay(entry.measuredAt, store.now()),
                ),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteBodyWeight(entry.id)
                asksToDelete = false
                onDismiss()
            },
            onDismiss = { asksToDelete = false },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MeasuredDayDialog(
    selected: LocalDate,
    today: LocalDate,
    onSelect: (LocalDate) -> Unit,
    onDismiss: () -> Unit,
) {
    // The date picker works with midnight in UTC, whatever the time zone of the device is.
    val lastDay = today.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    val pickerState =
        rememberDatePickerState(
            initialSelectedDateMillis =
                selected.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates =
                object : SelectableDates {
                    override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                        utcTimeMillis <= lastDay

                    override fun isSelectableYear(year: Int): Boolean = year <= today.year
                },
        )
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(
                onClick = {
                    pickerState.selectedDateMillis?.let {
                        onSelect(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate())
                    }
                }
            ) {
                Text(stringResource(R.string.common_ok))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    ) {
        DatePicker(state = pickerState)
    }
}
