package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/**
 * Suggests a lighter start after a break or a reset after a stagnation, each with its two answers.
 */
@Composable
fun ResetSuggestion(
    item: ActiveExerciseItem,
    kind: WeightKind,
    weightUnit: WeightUnit,
    darkTheme: Boolean,
    onApply: () -> Unit,
    onKeep: () -> Unit,
) {
    val warningBg = if (darkTheme) GymThemeTokens.WarningBgDark else GymThemeTokens.WarningBgLight
    val warningFg =
        if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight
    Surface(
        color = warningBg,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth(),
    ) {
        val breakWeeks = item.breakWeeks
        if (breakWeeks != null) {
            BreakSuggestion(
                weeks = breakWeeks,
                lighterWeight =
                    AppFormatting.formatWeight(
                        item.resetWeight,
                        kind,
                        weightUnit,
                    ),
                currentWeight =
                    AppFormatting.formatWeight(
                        item.workingWeight,
                        kind,
                        weightUnit,
                    ),
                color = warningFg,
                onApply = onApply,
                onKeep = onKeep,
            )
        } else {
            StagnationHint(
                text = resetText(item, kind, weightUnit),
                color = warningFg,
                onApply = onApply,
                onKeep = onKeep,
            )
        }
    }
}

/** Names the repetitions of a reset at the same weight, otherwise the lower weight. */
@Composable
private fun resetText(item: ActiveExerciseItem, kind: WeightKind, unit: WeightUnit): String {
    val reps = item.resetReps
    val weight = AppFormatting.formatWeight(item.resetWeight, kind, unit)
    return when {
        reps != null -> stringResource(R.string.workout_repetition_reset, reps.joinToString(", "))
        else -> stringResource(R.string.workout_stagnation_reset, weight)
    }
}

/** Suggested reset with its two answers. With large text the answers move below the reason. */
@Composable
private fun StagnationHint(text: String, color: Color, onApply: () -> Unit, onKeep: () -> Unit) {
    val hint =
        @Composable { modifier: Modifier ->
            Text(
                text = text,
                color = color,
                style = MaterialTheme.typography.bodySmall,
                modifier = modifier,
            )
        }
    val answers =
        @Composable {
            TextButton(onClick = onApply) {
                Text(
                    stringResource(R.string.workout_apply_reset),
                    color = color,
                    fontWeight = FontWeight.Bold,
                )
            }
            IconButton(onClick = onKeep) {
                Icon(
                    Icons.Filled.Close,
                    contentDescription = stringResource(R.string.workout_keep_weight),
                    tint = color,
                )
            }
        }
    if (LocalDensity.current.fontScale > 1.2f) {
        Column(modifier = Modifier.padding(start = 12.dp, top = 8.dp)) {
            hint(Modifier.padding(end = 12.dp))
            Row(verticalAlignment = Alignment.CenterVertically) { answers() }
        }
    } else {
        Row(
            modifier = Modifier.padding(start = 12.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            hint(Modifier.weight(1f))
            answers()
        }
    }
}

/** Offers a lighter start after a long break. Without an answer the weight stays the same. */
@Composable
private fun BreakSuggestion(
    weeks: Int,
    lighterWeight: String,
    currentWeight: String,
    color: Color,
    onApply: () -> Unit,
    onKeep: () -> Unit,
) {
    val answers =
        @Composable { modifier: Modifier ->
            Button(
                onClick = onApply,
                contentPadding = PaddingValues(8.dp),
                modifier = modifier.heightIn(min = 48.dp),
            ) {
                Text(
                    stringResource(R.string.workout_break_use, lighterWeight),
                    textAlign = TextAlign.Center,
                )
            }
            OutlinedButton(
                onClick = onKeep,
                contentPadding = PaddingValues(8.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = color),
                border = BorderStroke(1.dp, color),
                modifier = modifier.heightIn(min = 48.dp),
            ) {
                Text(
                    stringResource(R.string.workout_break_keep, currentWeight),
                    textAlign = TextAlign.Center,
                )
            }
        }
    Column(
        modifier = Modifier.padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        val weeksOff = stringResource(R.string.workout_break_weeks_off, weeks)
        val question = stringResource(R.string.workout_break_question)
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(weeksOff) }
                append(" $question")
            },
            color = color,
            style = MaterialTheme.typography.bodySmall,
        )
        if (LocalDensity.current.fontScale > 1.2f) {
            answers(Modifier.fillMaxWidth())
        } else {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.height(IntrinsicSize.Min),
            ) {
                answers(Modifier.weight(1f).fillMaxHeight())
            }
        }
    }
}
