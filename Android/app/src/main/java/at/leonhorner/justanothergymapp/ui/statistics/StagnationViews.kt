package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.statistics.StagnatingVariant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.training.trainingDayName
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/** Says which variants make no progress. One opens its own page, several a list. */
@Composable
fun StagnationCard(
    state: GymStoreState,
    stagnating: List<StagnatingVariant>,
    darkTheme: Boolean,
    onOpen: (StatisticsPage) -> Unit,
) {
    // A variant can stagnate on several training days.
    val variantIds = stagnating.map { it.variantId }.distinct()
    val names =
        variantIds
            .map { id ->
                state.snapshot.exerciseName(
                    state.snapshot.variants.firstOrNull { it.id == id }?.exerciseId
                )
            }
            .distinct()
    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        GymListRow(
            title =
                pluralStringResource(
                    R.plurals.stats_stagnation_count,
                    variantIds.size,
                    variantIds.size,
                ),
            subtitle = names.joinToString(", "),
            leading = {
                Icon(
                    Icons.Filled.Warning,
                    contentDescription = null,
                    tint = warningColor(darkTheme),
                )
            },
            onClick = {
                onOpen(
                    variantIds.singleOrNull()?.let { StatisticsPage.VariantDetails(it) }
                        ?: StatisticsPage.Stagnation
                )
            },
        )
    }
}

/** Every variant without progress, with the suggested way out. */
@Composable
fun StagnationSheet(
    store: GymStore,
    onOpen: (StatisticsPage) -> Unit,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val stagnating = remember(state) { state.stagnatingVariants() }
    GymFullScreenSheet(
        title = stringResource(R.string.stats_stagnation),
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
        ) {
            item {
                GymSectionCard(
                    footer = stagnationHint(state, stagnating),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    stagnating.forEachIndexed { index, item ->
                        if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                        Row(
                            modifier =
                                Modifier.fillMaxWidth()
                                    .clickable(role = Role.Button) {
                                        onOpen(StatisticsPage.VariantDetails(item.variantId))
                                    }
                                    .padding(horizontal = 16.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    state.snapshot.variants
                                        .firstOrNull { it.id == item.variantId }
                                        ?.let { state.snapshot.variantTitle(it) }
                                        ?: stringResource(R.string.stats_variant_fallback),
                                    style = MaterialTheme.typography.bodyLarge,
                                )
                                StagnationDetails(state, item)
                            }
                            GymChevron()
                        }
                    }
                }
            }
        }
    }
}

/** Notice on the page of a variant. */
@Composable
fun StagnationNotice(
    state: GymStoreState,
    stagnating: List<StagnatingVariant>,
    darkTheme: Boolean,
) {
    GymSectionCard {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(
                Icons.Filled.Warning,
                contentDescription = null,
                tint = warningColor(darkTheme),
                modifier = Modifier.size(20.dp),
            )
            Text(
                stringResource(R.string.stats_stagnation_title),
                style = MaterialTheme.typography.titleMedium,
                color = warningColor(darkTheme),
                modifier = Modifier.semantics { heading() },
            )
        }
        stagnating.forEach {
            Spacer(Modifier.height(8.dp))
            StagnationDetails(state, it)
        }
        stagnationHint(state, stagnating)?.let {
            Spacer(Modifier.height(8.dp))
            Text(
                it,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

private fun warningColor(darkTheme: Boolean): Color =
    if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight

/** Says where the suggested reset can be applied, or `null` without one. */
@Composable
private fun stagnationHint(state: GymStoreState, stagnating: List<StagnatingVariant>): String? {
    val hasReset = stagnating.any { it.resetWeight != null || it.resetReps != null }
    return if (state.suggestsWeights && hasReset) {
        stringResource(R.string.stats_stagnation_hint)
    } else {
        null
    }
}

/** Since when a variant makes no progress and what the next workout suggests. */
@Composable
private fun StagnationDetails(state: GymStoreState, item: StagnatingVariant) {
    val kind =
        state.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
            ?: WeightKind.absolute
    val load = AppFormatting.formatWeight(item.workingWeight, kind, item.weightUnit)
    val facts =
        listOfNotNull(
            item.trainingDayId?.let(state.snapshot::trainingDayName),
            stringResource(R.string.stats_flat_sessions, item.sessionsWithoutProgress, load),
        )
    val suggestions =
        listOfNotNull(
                item.resetReps?.let {
                    stringResource(R.string.stats_suggested_reps, it.joinToString(", "))
                },
                item.resetWeight?.let {
                    stringResource(
                        R.string.stats_suggested_weight,
                        AppFormatting.formatWeight(it, kind, item.weightUnit),
                    )
                },
            )
            .takeIf { state.suggestsWeights }
            .orEmpty()
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        facts.forEach {
            Text(
                it,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        suggestions.forEach { Text(it, style = MaterialTheme.typography.bodySmall) }
    }
}
