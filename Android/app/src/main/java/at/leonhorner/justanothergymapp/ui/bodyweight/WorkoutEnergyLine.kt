package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutEnergyEstimator
import at.leonhorner.justanothergymapp.data.AppFormatting
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Estimated calories of a workout, with a quiet hint while the body weight is missing or old. */
@Composable
internal fun WorkoutEnergyLine(
    startedAt: Instant,
    durationSeconds: Int?,
    bodyWeights: List<BodyWeightEntry>,
    unit: WeightUnit,
    onLogWeight: () -> Unit,
) {
    val estimate = WorkoutEnergyEstimator.estimate(startedAt, durationSeconds, bodyWeights)
    Column(modifier = Modifier.fillMaxWidth().padding(top = 12.dp)) {
        if (estimate != null) {
            Text(
                text = stringResource(R.string.energy_estimate, estimate.kilocalories),
                style = MaterialTheme.typography.bodyMedium,
            )
        }
        if (estimate?.isBodyWeightOutdated == true) {
            val day =
                DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
                    .withZone(ZoneId.systemDefault())
                    .format(estimate.bodyWeight.measuredAt)
            val weight = AppFormatting.formatWeight(estimate.bodyWeight.weight, unit = unit)
            Hint(stringResource(R.string.energy_outdated_weight, weight, day), onLogWeight)
        } else if (bodyWeights.isEmpty()) {
            Hint(stringResource(R.string.energy_no_weight), onLogWeight)
        }
    }
}

@Composable
private fun Hint(text: String, onClick: () -> Unit) {
    Box(
        contentAlignment = Alignment.CenterStart,
        modifier =
            Modifier.fillMaxWidth()
                .clickable(
                    role = Role.Button,
                    onClickLabel = stringResource(R.string.body_weight_add),
                    onClick = onClick,
                )
                .heightIn(min = 48.dp),
    ) {
        Text(
            text,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
