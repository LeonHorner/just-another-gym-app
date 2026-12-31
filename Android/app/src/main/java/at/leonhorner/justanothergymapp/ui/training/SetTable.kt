package at.leonhorner.justanothergymapp.ui.training

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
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
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.SetComparison
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.WorkoutColumn
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

private val MIN_TARGET = 48.dp
private val CELL_GAP = 4.dp
private val ROW_PADDING = 4.dp
private val CELL_PADDING = 6.dp
private val MIN_WEIGHT_WIDTH = 68.dp
private val NO_VALUE = "—"

private data class SetRowTexts(
    val label: String,
    /** Counts the sets of the same type from 1. */
    val number: Int,
    val previous: String,
    val weight: String,
    val reps: String,
    val rir: String,
    val tenRM: String,
    val comparison: SetComparison?,
)

private data class SetColumnWidths(val label: Dp, val weight: Dp, val reps: Dp, val extra: Dp)

/** Sets of one exercise. The layout adapts to the font size so that no value is cut off. */
@Composable
fun SetTable(
    item: ActiveExerciseItem,
    weightKind: WeightKind,
    weightUnit: WeightUnit,
    column: WorkoutColumn,
    completedForeground: Color,
    canCheckOff: (Int) -> Boolean,
    onCheckOff: (Int) -> Unit,
    onEditValues: (Int) -> Unit,
    onAddWarmUp: () -> Unit,
    onAddSet: () -> Unit,
    onRemoveSet: () -> Unit,
    onEditRest: () -> Unit,
) {
    val rows = setRowTexts(item, weightKind, weightUnit)
    val equalText = stringResource(R.string.workout_comparison_equal)
    val comparisons = rows.map { row ->
        row.comparison?.let {
            when (it.result) {
                SetComparison.Result.Better -> "▲ ${AppFormatting.formatDifference(it, weightUnit)}"
                SetComparison.Result.Equal -> equalText
                SetComparison.Result.Lower -> "▼ ${AppFormatting.formatDifference(it, weightUnit)}"
            }
        }
    }
    val tenRMLabel = stringResource(R.string.workout_column_10rm)
    val comparisonStyle = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold)
    val headerStyle = MaterialTheme.typography.labelMedium
    val headerColor = MaterialTheme.colorScheme.onSurfaceVariant
    val valueStyle = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold)
    val previousStyle = MaterialTheme.typography.bodySmall
    val previousLabel = stringResource(R.string.workout_prev)
    val repsLabel = stringResource(R.string.workout_reps)
    val unitLabel = weightUnit.rawValue
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()

    fun widest(texts: List<String>, style: TextStyle): Dp =
        with(density) {
            (texts.maxOfOrNull { measurer.measure(it, style, softWrap = false).size.width } ?: 0)
                .toDp()
        }

    fun columnWidth(header: String, values: List<String>, min: Dp): Dp =
        maxOf(
            min,
            widest(listOf(header), headerStyle),
            widest(values, valueStyle) + CELL_PADDING * 2,
        )

    val widths =
        SetColumnWidths(
            label = maxOf(34.dp, widest(rows.map { it.label }, valueStyle)),
            weight = columnWidth(unitLabel, rows.map { it.weight }, MIN_WEIGHT_WIDTH),
            reps = columnWidth(repsLabel, rows.map { it.reps }, MIN_TARGET),
            extra =
                when (column) {
                    WorkoutColumn.None -> 0.dp
                    WorkoutColumn.Rir -> columnWidth("RIR", rows.map { it.rir }, MIN_TARGET)
                    WorkoutColumn.TenRM ->
                        maxOf(
                            columnWidth(tenRMLabel, rows.map { it.tenRM }, MIN_TARGET),
                            widest(comparisons.filterNotNull(), comparisonStyle),
                        )
                },
        )
    val previousWidth =
        maxOf(
            widest(listOf(previousLabel), headerStyle),
            widest(rows.map { it.previous }, previousStyle),
        )
    val cellsWidth =
        widths.label +
            widths.weight +
            widths.reps +
            MIN_TARGET +
            CELL_GAP * 4 +
            ROW_PADDING * 2 +
            if (column != WorkoutColumn.None) widths.extra + CELL_GAP else 0.dp

    // With large text the button moves below the title.
    FlowRow(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = stringResource(R.string.workout_sets_title),
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.padding(start = ROW_PADDING),
        )
        // Stands above the sets, because a warm-up is added before them.
        AddSetButton(
            label = R.string.workout_warmup,
            description = R.string.workout_add_warmup,
            color = MaterialTheme.colorScheme.primary,
            onClick = onAddWarmUp,
        )
    }

    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        // One dp of tolerance avoids clipping through rounding.
        val layout =
            SetTableLayout.choose(maxWidth.value, cellsWidth.value, previousWidth.value + 1f)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (layout != SetTableLayout.Stacked && item.sets.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING),
                    horizontalArrangement = Arrangement.spacedBy(CELL_GAP),
                ) {
                    Text(
                        "#",
                        style = headerStyle,
                        color = headerColor,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.width(widths.label),
                    )
                    Text(
                        text = if (layout == SetTableLayout.PreviousInColumn) previousLabel else "",
                        style = headerStyle,
                        color = headerColor,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        unitLabel,
                        style = headerStyle,
                        color = headerColor,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.width(widths.weight),
                    )
                    Text(
                        repsLabel,
                        style = headerStyle,
                        color = headerColor,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.width(widths.reps),
                    )
                    if (column != WorkoutColumn.None) {
                        Text(
                            if (column == WorkoutColumn.Rir) "RIR" else tenRMLabel,
                            style = headerStyle,
                            color = headerColor,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.width(widths.extra),
                        )
                    }
                    Spacer(Modifier.width(MIN_TARGET))
                }
            }

            item.sets.forEachIndexed { index, row ->
                val texts = rows[index]
                // The next set stands out, an open one can be filled in and a logged one steps
                // back.
                val isNext = item.nextUnloggedSetIndex == index
                val foreground =
                    if (row.isCompleted) MaterialTheme.colorScheme.onSurfaceVariant
                    else MaterialTheme.colorScheme.onSurface
                val secondary = MaterialTheme.colorScheme.onSurfaceVariant
                val primary = MaterialTheme.colorScheme.primary
                val cell =
                    when {
                        isNext ->
                            Modifier.background(
                                    MaterialTheme.colorScheme.surface,
                                    MaterialTheme.shapes.small,
                                )
                                .border(
                                    1.dp,
                                    primary.copy(alpha = 0.3f),
                                    MaterialTheme.shapes.small,
                                )
                        row.isCompleted -> Modifier
                        else ->
                            Modifier.background(
                                MaterialTheme.colorScheme.onSurface.copy(alpha = 0.07f),
                                MaterialTheme.shapes.small,
                            )
                    }
                val openInput = { onEditValues(index) }
                val setName =
                    stringResource(
                        if (row.type == SetType.working) R.string.workout_set_number
                        else R.string.workout_warmup_number,
                        texts.number,
                    )
                val hasWeight = weightKind != WeightKind.bodyweight

                Column(
                    modifier =
                        Modifier.fillMaxWidth()
                            .background(
                                if (isNext) primary.copy(alpha = 0.10f) else Color.Transparent,
                                MaterialTheme.shapes.medium,
                            )
                            .padding(ROW_PADDING)
                ) {
                    val label =
                        @Composable { modifier: Modifier ->
                            SetBadge(
                                text = texts.label,
                                isNext = !row.isCompleted && canCheckOff(index),
                                isCompleted = row.isCompleted,
                                completedForeground = completedForeground,
                                modifier = modifier,
                            )
                        }
                    val action =
                        @Composable {
                            SetActionButton(
                                setName = setName,
                                row = row,
                                canCheckOff = canCheckOff(index),
                                onCheckOff = { onCheckOff(index) },
                            )
                        }

                    val tenRM =
                        @Composable { modifier: Modifier, alignment: Alignment.Horizontal ->
                            TenRMValue(
                                setName = setName,
                                texts = texts,
                                comparisonText = comparisons[index],
                                unit = weightUnit,
                                style = valueStyle.copy(fontWeight = FontWeight.Medium),
                                comparisonStyle = comparisonStyle,
                                color = if (row.type == SetType.working) foreground else secondary,
                                betterColor = completedForeground,
                                alignment = alignment,
                                modifier = modifier,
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
                        StackedValue(
                            setName,
                            weightUnitLabel(weightUnit),
                            texts.weight,
                            valueStyle,
                            foreground,
                            hasWeight,
                            openInput,
                            cell,
                        )
                        StackedValue(
                            setName,
                            repsLabel,
                            texts.reps,
                            valueStyle,
                            foreground,
                            true,
                            openInput,
                            cell,
                        )
                        if (column == WorkoutColumn.TenRM && row.type == SetType.working)
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier =
                                    Modifier.fillMaxWidth()
                                        .padding(top = CELL_GAP)
                                        .heightIn(min = MIN_TARGET)
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                            ) {
                                Text(
                                    tenRMLabel,
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = foreground,
                                    modifier = Modifier.weight(1f).clearAndSetSemantics {},
                                )
                                tenRM(Modifier.padding(start = 8.dp), Alignment.End)
                            }
                        if (column == WorkoutColumn.Rir)
                            StackedValue(
                                setName,
                                "RIR",
                                texts.rir,
                                valueStyle,
                                foreground,
                                true,
                                openInput,
                                cell,
                            )
                    } else {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(CELL_GAP),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            label(Modifier.width(widths.label))
                            Text(
                                text =
                                    if (layout == SetTableLayout.PreviousInColumn) texts.previous
                                    else "",
                                style = previousStyle,
                                color = secondary,
                                maxLines = 1,
                                modifier = Modifier.weight(1f),
                            )
                            ValueCell(
                                setName,
                                weightUnitLabel(weightUnit),
                                texts.weight,
                                valueStyle,
                                foreground,
                                hasWeight,
                                openInput,
                                Modifier.width(widths.weight).then(cell),
                            )
                            ValueCell(
                                setName,
                                repsLabel,
                                texts.reps,
                                valueStyle,
                                foreground,
                                true,
                                openInput,
                                Modifier.width(widths.reps).then(cell),
                            )
                            if (column == WorkoutColumn.TenRM)
                                tenRM(
                                    Modifier.width(widths.extra),
                                    Alignment.CenterHorizontally,
                                )
                            if (column == WorkoutColumn.Rir) {
                                ValueCell(
                                    setName,
                                    "RIR",
                                    texts.rir,
                                    valueStyle,
                                    foreground,
                                    true,
                                    openInput,
                                    Modifier.width(widths.extra).then(cell),
                                )
                            }
                            action()
                        }
                        if (layout == SetTableLayout.PreviousBelow && row.type == SetType.working) {
                            Text(
                                text = "$previousLabel: ${texts.previous}",
                                style = previousStyle,
                                color = secondary,
                                modifier =
                                    Modifier.padding(
                                        start = widths.label + CELL_GAP,
                                        bottom = 2.dp,
                                    ),
                            )
                        }
                    }
                }
            }
        }
    }

    FlowRow(
        // The same distances as between the set rows. The button adds the start padding itself.
        modifier = Modifier.fillMaxWidth().padding(top = CELL_GAP + ROW_PADDING, end = ROW_PADDING),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        // Looks like the next row of the table, where the new set appears.
        AddSetButton(
            label = R.string.workout_add_set,
            description = R.string.workout_add_working_set,
            color = MaterialTheme.colorScheme.primary,
            onClick = onAddSet,
            iconFrame = Modifier.size(widths.label, 34.dp).dashedFrame(),
        )
        TextButton(
            onClick = onEditRest,
            contentPadding = PaddingValues(horizontal = CELL_PADDING),
            modifier = Modifier.heightIn(min = MIN_TARGET),
        ) {
            Icon(Icons.Filled.Timer, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(CELL_GAP))
            Text(
                stringResource(
                    R.string.workout_rest_value,
                    AppFormatting.formatCountdown(item.restSeconds),
                )
            )
        }
        // Logged sets are only deleted one by one, in their input.
        IconButton(
            onClick = onRemoveSet,
            enabled = item.lastOpenWorkingSetIndex != null,
            colors =
                IconButtonDefaults.iconButtonColors(
                    contentColor = MaterialTheme.colorScheme.onSurfaceVariant
                ),
        ) {
            Icon(
                Icons.Outlined.Delete,
                contentDescription = stringResource(R.string.workout_delete_last_open_set),
            )
        }
    }
}

@Composable
private fun AddSetButton(
    @StringRes label: Int,
    @StringRes description: Int,
    color: Color,
    onClick: () -> Unit,
    iconFrame: Modifier = Modifier,
) {
    val text = stringResource(description)
    TextButton(
        onClick = onClick,
        colors = ButtonDefaults.textButtonColors(contentColor = color),
        contentPadding = PaddingValues(horizontal = ROW_PADDING),
        modifier = Modifier.heightIn(min = MIN_TARGET).semantics { contentDescription = text },
    ) {
        Box(contentAlignment = Alignment.Center, modifier = iconFrame) {
            Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
        }
        Spacer(Modifier.width(CELL_GAP))
        Text(stringResource(label), modifier = Modifier.clearAndSetSemantics {})
    }
}

/** Dashed frame of a set that does not exist yet. */
@Composable
private fun Modifier.dashedFrame(): Modifier {
    val color = MaterialTheme.colorScheme.primary.copy(alpha = 0.5f)
    return drawBehind {
        val stroke = 1.5.dp.toPx()
        drawRoundRect(
            color = color,
            topLeft = Offset(stroke / 2, stroke / 2),
            size = Size(size.width - stroke, size.height - stroke),
            cornerRadius = CornerRadius(10.dp.toPx()),
            style =
                Stroke(
                    width = stroke,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())),
                ),
        )
    }
}

@Composable
private fun weightUnitLabel(unit: WeightUnit): String =
    "${stringResource(R.string.workout_weight)} (${unit.rawValue})"

private fun setRowTexts(
    item: ActiveExerciseItem,
    weightKind: WeightKind,
    unit: WeightUnit,
): List<SetRowTexts> {
    var workingCount = 0
    var warmUpCount = 0
    return item.sets.map { row ->
        val isWorking = row.type == SetType.working
        if (isWorking) workingCount += 1 else warmUpCount += 1
        val previous = if (isWorking) item.previousSets.getOrNull(workingCount - 1) else null
        val weight = row.weight ?: row.suggestedWeight
        val reps = row.reps ?: row.suggestedReps
        val shown = WorkoutSet(type = row.type, weight = weight, reps = reps)
        SetRowTexts(
            label = if (isWorking) "$workingCount" else "W",
            number = if (isWorking) workingCount else warmUpCount,
            previous =
                previous?.let { AppFormatting.formatSetCompact(it, weightKind, unit) } ?: NO_VALUE,
            weight =
                AppFormatting.formatSignedWeightCell(
                    weight,
                    weightKind,
                    unit,
                ),
            reps = reps?.toString() ?: NO_VALUE,
            rir = row.rir?.toString() ?: NO_VALUE,
            tenRM =
                StatisticsEngine.estimated10RM(shown, weightKind)?.let {
                    AppFormatting.formatTenRM(it, unit)
                } ?: NO_VALUE,
            comparison = previous?.let { StatisticsEngine.compareSets(shown, it, weightKind) },
        )
    }
}

/** Estimated 10RM and its comparison. Calculated, so it does not look like a value to tap. */
@Composable
private fun TenRMValue(
    setName: String,
    texts: SetRowTexts,
    comparisonText: String?,
    unit: WeightUnit,
    style: TextStyle,
    comparisonStyle: TextStyle,
    color: Color,
    betterColor: Color,
    alignment: Alignment.Horizontal,
    modifier: Modifier,
) {
    val spokenComparison =
        texts.comparison?.let {
            val difference = AppFormatting.formatDifference(it, unit)
            when (it.result) {
                SetComparison.Result.Better ->
                    "${stringResource(R.string.workout_comparison_better_spoken)}, $difference"
                SetComparison.Result.Equal ->
                    stringResource(R.string.workout_comparison_equal_spoken)
                SetComparison.Result.Lower ->
                    "${stringResource(R.string.workout_comparison_lower_spoken)}, $difference"
            }
        }
    val label = stringResource(R.string.workout_estimated_10rm)
    val description =
        "$setName, $label: ${listOfNotNull(texts.tenRM, spokenComparison).joinToString()}"
    Column(
        horizontalAlignment = alignment,
        modifier = modifier.clearAndSetSemantics { contentDescription = description },
    ) {
        Text(texts.tenRM, style = style, color = color, softWrap = false)
        if (comparisonText != null)
            Text(
                comparisonText,
                style = comparisonStyle,
                color =
                    if (texts.comparison?.result == SetComparison.Result.Better) betterColor
                    else MaterialTheme.colorScheme.onSurfaceVariant,
                softWrap = false,
            )
    }
}

@Composable
private fun ValueCell(
    setName: String,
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
        modifier =
            modifier
                .heightIn(min = MIN_TARGET)
                .clip(MaterialTheme.shapes.small)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                .semantics(mergeDescendants = true) {
                    contentDescription = "$setName, $label: $value"
                },
    ) {
        Text(value, style = style, color = color, softWrap = false)
    }
}

@Composable
private fun StackedValue(
    setName: String,
    label: String,
    value: String,
    style: TextStyle,
    color: Color,
    enabled: Boolean,
    onClick: () -> Unit,
    cell: Modifier,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier =
            Modifier.fillMaxWidth()
                .padding(top = CELL_GAP)
                .heightIn(min = MIN_TARGET)
                .then(cell)
                .clip(MaterialTheme.shapes.small)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                .clearAndSetSemantics { contentDescription = "$setName, $label: $value" }
                .padding(horizontal = 12.dp, vertical = 6.dp),
    ) {
        Text(
            label,
            style = MaterialTheme.typography.bodyMedium,
            color = color,
            modifier = Modifier.weight(1f),
        )
        Text(value, style = style, color = color, modifier = Modifier.padding(start = 8.dp))
    }
}

@Composable
private fun SetActionButton(
    setName: String,
    row: ActiveSetRow,
    canCheckOff: Boolean,
    onCheckOff: () -> Unit,
) {
    val description =
        stringResource(
            when {
                row.isCompleted -> R.string.workout_uncheck_set
                canCheckOff -> R.string.workout_log_set
                else -> R.string.workout_previous_set_first
            }
        )
    val container =
        if (row.isCompleted) GymThemeTokens.SolidGreen else MaterialTheme.colorScheme.primary
    val content = if (row.isCompleted) Color.White else MaterialTheme.colorScheme.onPrimary
    val shape = MaterialTheme.shapes.small
    // The visible square is smaller than the touch target.
    Box(
        contentAlignment = Alignment.Center,
        modifier =
            Modifier.size(MIN_TARGET)
                .clip(MaterialTheme.shapes.small)
                .clickable(enabled = canCheckOff, role = Role.Button, onClick = onCheckOff)
                .semantics { contentDescription = "$setName, $description" },
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier =
                Modifier.size(40.dp)
                    .then(
                        if (canCheckOff) Modifier.background(container, shape)
                        else
                            Modifier.border(1.5.dp, MaterialTheme.colorScheme.outlineVariant, shape)
                    ),
        ) {
            if (canCheckOff) Icon(Icons.Filled.Check, contentDescription = null, tint = content)
        }
    }
}

/** Number of the set, or "W" for a warm-up. The next set to log is highlighted. */
@Composable
private fun SetBadge(
    text: String,
    isNext: Boolean,
    isCompleted: Boolean,
    completedForeground: Color,
    modifier: Modifier,
) {
    val container =
        when {
            isCompleted -> completedForeground.copy(alpha = 0.16f)
            isNext -> MaterialTheme.colorScheme.primaryContainer
            else -> MaterialTheme.colorScheme.surfaceVariant
        }
    val content =
        when {
            isCompleted -> completedForeground
            isNext -> MaterialTheme.colorScheme.onPrimaryContainer
            else -> MaterialTheme.colorScheme.onSurfaceVariant
        }
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.heightIn(min = 34.dp).background(container, RoundedCornerShape(10.dp)),
    ) {
        Text(text, style = MaterialTheme.typography.labelLarge, color = content)
    }
}
