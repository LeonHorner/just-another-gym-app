package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.PlateBreakdown
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.plateBreakdown
import at.leonhorner.justanothergymapp.core.model.plateSetFor
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/** The plates to load, and the nearest possible weight when the plates cannot reach the target. */
@Composable
fun PlateBreakdownText(
    breakdown: PlateBreakdown,
    kind: WeightKind,
    unit: WeightUnit,
    darkTheme: Boolean = isSystemInDarkTheme(),
) {
    val isGerman = AppFormatting.isGermanLocale()
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            text = AppFormatting.formatPlates(breakdown, unit, isGerman),
            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            color = MaterialTheme.colorScheme.primary,
        )
        if (!breakdown.isExact) {
            val warning =
                if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(
                    Icons.Filled.Warning,
                    contentDescription = null,
                    tint = warning,
                    modifier = Modifier.size(16.dp),
                )
                Text(
                    text = AppFormatting.formatNearestWeight(breakdown, kind, unit, isGerman),
                    style = MaterialTheme.typography.bodySmall,
                    color = warning,
                )
            }
        }
    }
}

/** Shows the plates of the next set. Tapping it opens the plate sets of the gym. */
@Composable
fun PlateLoadButton(
    variant: Variant,
    gym: Gym,
    weight: Double?,
    unit: WeightUnit,
    darkTheme: Boolean,
    onClick: () -> Unit,
) {
    val plateSet = gym.plateSetFor(variant.id)
    val breakdown =
        remember(variant, plateSet, weight) { plateSet?.let { variant.plateBreakdown(weight, it) } }
    val shape = RoundedCornerShape(12.dp)
    Surface(color = MaterialTheme.colorScheme.surfaceContainerHighest, shape = shape) {
        Row(
            modifier =
                Modifier.fillMaxWidth()
                    .clip(shape)
                    .clickable(
                        role = Role.Button,
                        onClickLabel = stringResource(R.string.plates_open_sets),
                        onClick = onClick,
                    )
                    .heightIn(min = 48.dp)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(
                Icons.Filled.FitnessCenter,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(20.dp),
            )
            Column(modifier = Modifier.weight(1f)) {
                breakdown?.let { PlateBreakdownText(it, variant.weightKind, unit, darkTheme) }
                if (plateSet == null) {
                    Text(
                        text = stringResource(R.string.plates_set_up),
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.primary,
                    )
                } else {
                    Text(
                        text = plateCaption(variant, plateSet, unit),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            Icon(
                Icons.Filled.UnfoldMore,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
private fun plateCaption(variant: Variant, plateSet: PlateSet, unit: WeightUnit): String {
    val base =
        variant.normalizedBaseWeight?.takeIf { variant.weightKind == WeightKind.absolute }
            ?: return plateSet.name
    val formatted = AppFormatting.formatWeight(base, unit = unit)
    return "${plateSet.name} · ${stringResource(R.string.variants_base_weight_summary, formatted)}"
}
