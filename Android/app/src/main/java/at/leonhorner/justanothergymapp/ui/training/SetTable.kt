package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveSetRow

private val MIN_TARGET = 48.dp
private val CELL_GAP = 4.dp
private val ROW_PADDING = 4.dp
private val CELL_PADDING = 4.dp
private val MIN_WEIGHT_WIDTH = 60.dp
private val NO_VALUE = "—"

private data class SetRowTexts(val label: String, val previous: String, val weight: String, val reps: String, val rir: String)

private data class SetColumnWidths(val label: Dp, val weight: Dp, val reps: Dp, val rir: Dp)

/** Sets of one exercise. The layout adapts to the font size so that no value is cut off. */
@Composable
fun SetTable(
    item: ActiveExerciseItem,
    weightKind: WeightKind,
    weightUnit: WeightUnit,
    showRir: Boolean,
    isEditing: Boolean,
    completedBackground: Color,
    completedForeground: Color,
    onEditingChange: (Boolean) -> Unit,
    canCheckOff: (Int) -> Boolean,
    onCheckOff: (Int) -> Unit,
    onDelete: (Int) -> Unit,
    onEditValues: (Int) -> Unit,
) {
    val rows = setRowTexts(item, weightKind)
    val headerStyle = MaterialTheme.typography.labelSmall
    val valueStyle = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold)
    val previousStyle = MaterialTheme.typography.bodySmall
    val previousLabel = stringResource(R.string.workout_prev)
    val repsLabel = stringResource(R.string.workout_reps)
    val unitLabel = weightUnit.rawValue
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()

    fun widest(texts: List<String>, style: TextStyle): Dp =
        with(density) { (texts.maxOfOrNull { measurer.measure(it, style, softWrap = false).size.width } ?: 0).toDp() }

    fun column(header: String, values: List<String>, min: Dp): Dp =
        maxOf(min, widest(listOf(header), headerStyle), widest(values, valueStyle) + CELL_PADDING * 2)

    val widths = SetColumnWidths(
        label = maxOf(28.dp, widest(rows.map { it.label }, valueStyle)),
        weight = column(unitLabel, rows.map { it.weight }, MIN_WEIGHT_WIDTH),
        reps = column(repsLabel, rows.map { it.reps }, MIN_TARGET),
        rir = column("RIR", rows.map { it.rir }, MIN_TARGET),
    )
    val previousWidth = maxOf(widest(listOf(previousLabel), headerStyle), widest(rows.map { it.previous }, previousStyle))
    val cellsWidth = widths.label + widths.weight + widths.reps + MIN_TARGET + CELL_GAP * 4 + ROW_PADDING * 2 +
        if (showRir) widths.rir + CELL_GAP else 0.dp

    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            text = stringResource(R.string.workout_sets_title),
            style = MaterialTheme.typography.titleSmall,
            modifier = Modifier.weight(1f),
        )
        if (item.sets.isNotEmpty()) {
            TextButton(onClick = { onEditingChange(!isEditing) }) {
                Text(stringResource(if (isEditing) R.string.common_done else R.string.common_edit))
            }
        }
    }

    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        // One dp of tolerance avoids clipping through rounding.
        val layout = SetTableLayout.choose(maxWidth.value, cellsWidth.value, previousWidth.value + 1f)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (layout != SetTableLayout.Stacked && item.sets.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING),
                    horizontalArrangement = Arrangement.spacedBy(CELL_GAP),
                ) {
                    Text("#", style = headerStyle, textAlign = TextAlign.Center, modifier = Modifier.width(widths.label))
                    Text(
                        text = if (layout == SetTableLayout.PreviousInColumn) previousLabel else "",
                        style = headerStyle,
                        modifier = Modifier.weight(1f),
                    )
                    Text(unitLabel, style = headerStyle, textAlign = TextAlign.Center, modifier = Modifier.width(widths.weight))
                    Text(repsLabel, style = headerStyle, textAlign = TextAlign.Center, modifier = Modifier.width(widths.reps))
                    if (showRir) {
                        Text("RIR", style = headerStyle, textAlign = TextAlign.Center, modifier = Modifier.width(widths.rir))
                    }
                    Spacer(Modifier.width(MIN_TARGET))
                }
            }

            item.sets.forEachIndexed { index, row ->
                val texts = rows[index]
                val foreground = if (row.isCompleted) completedForeground else MaterialTheme.colorScheme.onSurface
                val secondary = if (row.isCompleted) completedForeground else MaterialTheme.colorScheme.onSurfaceVariant
                val openInput = { onEditValues(index) }
                val hasWeight = weightKind != WeightKind.bodyweight

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(if (row.isCompleted) completedBackground else Color.Transparent, RoundedCornerShape(10.dp))
                        .padding(ROW_PADDING),
                ) {
                    val label = @Composable { modifier: Modifier ->
                        Text(
                            text = texts.label,
                            style = valueStyle,
                            color = if (row.type == SetType.warmUp && !row.isCompleted) MaterialTheme.colorScheme.primary else foreground,
                            textAlign = TextAlign.Center,
                            modifier = modifier,
                        )
                    }
                    val action = @Composable {
                        SetActionButton(
                            row = row,
                            isEditing = isEditing,
                            canCheckOff = canCheckOff(index),
                            completedForeground = completedForeground,
                            onCheckOff = { onCheckOff(index) },
                            onDelete = { onDelete(index) },
                        )
                    }

                    if (layout == SetTableLayout.Stacked) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            label(Modifier.widthIn(min = widths.label))
                            Text(
                                text = "$previousLabel: ${texts.previous}",
                                style = previousStyle,
                                color = secondary,
                                modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
                            )
                            action()
                        }
                        StackedValue(weightUnitLabel(weightUnit), texts.weight, valueStyle, foreground, hasWeight, openInput)
                        StackedValue(repsLabel, texts.reps, valueStyle, foreground, true, openInput)
                        if (showRir) StackedValue("RIR", texts.rir, valueStyle, foreground, true, openInput)
                    } else {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(CELL_GAP),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            label(Modifier.width(widths.label))
                            Text(
                                text = if (layout == SetTableLayout.PreviousInColumn) texts.previous else "",
                                style = previousStyle,
                                color = secondary,
                                maxLines = 1,
                                modifier = Modifier.weight(1f),
                            )
                            ValueCell(weightUnitLabel(weightUnit), texts.weight, valueStyle, foreground, hasWeight, openInput, Modifier.width(widths.weight))
                            ValueCell(repsLabel, texts.reps, valueStyle, foreground, true, openInput, Modifier.width(widths.reps))
                            if (showRir) {
                                ValueCell("RIR", texts.rir, valueStyle, foreground, true, openInput, Modifier.width(widths.rir))
                            }
                            action()
                        }
                        if (layout == SetTableLayout.PreviousBelow && row.type == SetType.working) {
                            Text(
                                text = "$previousLabel: ${texts.previous}",
                                style = previousStyle,
                                color = secondary,
                                modifier = Modifier.padding(start = widths.label + CELL_GAP, bottom = 2.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun weightUnitLabel(unit: WeightUnit): String = "${stringResource(R.string.workout_weight)} (${unit.rawValue})"

private fun setRowTexts(item: ActiveExerciseItem, weightKind: WeightKind): List<SetRowTexts> {
    var workingCount = 0
    return item.sets.map { row ->
        val isWorking = row.type == SetType.working
        if (isWorking) workingCount += 1
        val previous = if (isWorking) item.previousSets.getOrNull(workingCount - 1) else null
        SetRowTexts(
            label = if (isWorking) "$workingCount" else "W",
            previous = previous?.let { AppFormatting.formatSetCompact(it, weightKind) } ?: NO_VALUE,
            weight = AppFormatting.formatSignedWeightCell(row.weight ?: row.suggestedWeight, weightKind),
            reps = (row.reps ?: row.suggestedReps)?.toString() ?: NO_VALUE,
            rir = row.rir?.toString() ?: NO_VALUE,
        )
    }
}

@Composable
private fun ValueCell(
    label: String,
    value: String,
    style: TextStyle,
    color: Color,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier,
) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .heightIn(min = MIN_TARGET)
            .clip(RoundedCornerShape(8.dp))
            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = if (enabled) 0.06f else 0f))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = "$label: $value" },
    ) {
        Text(value, style = style, color = color, softWrap = false)
    }
}

@Composable
private fun StackedValue(
    label: String,
    value: String,
    style: TextStyle,
    color: Color,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = CELL_GAP)
            .heightIn(min = MIN_TARGET)
            .clip(RoundedCornerShape(8.dp))
            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = if (enabled) 0.06f else 0f))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = color, modifier = Modifier.weight(1f))
        Text(value, style = style, color = color, modifier = Modifier.padding(start = 8.dp))
    }
}

@Composable
private fun SetActionButton(
    row: ActiveSetRow,
    isEditing: Boolean,
    canCheckOff: Boolean,
    completedForeground: Color,
    onCheckOff: () -> Unit,
    onDelete: () -> Unit,
) {
    if (isEditing) {
        IconButton(onClick = onDelete) {
            Icon(
                Icons.Filled.Delete,
                contentDescription = stringResource(R.string.workout_delete_set),
                tint = MaterialTheme.colorScheme.error,
            )
        }
    } else {
        IconButton(enabled = canCheckOff, onClick = onCheckOff) {
            Icon(
                imageVector = if (row.isCompleted) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                contentDescription = stringResource(
                    when {
                        row.isCompleted -> R.string.workout_uncheck_set
                        canCheckOff -> R.string.workout_log_set
                        else -> R.string.workout_previous_set_first
                    },
                ),
                tint = when {
                    row.isCompleted -> completedForeground
                    canCheckOff -> MaterialTheme.colorScheme.primary
                    else -> MaterialTheme.colorScheme.outline
                },
            )
        }
    }
}
