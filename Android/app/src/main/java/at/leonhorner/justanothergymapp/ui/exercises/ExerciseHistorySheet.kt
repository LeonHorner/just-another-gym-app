package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ExerciseHistoryEntry
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.exerciseHistory
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymPickerRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.training.SessionDetailSheet
import at.leonhorner.justanothergymapp.ui.training.workoutTitle
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

private const val RECENT_COUNT = 3

/**
 * The last workouts with [variants] and the way to all of them. It opens the full history of the
 * exercise, limited to the variant if there is only one in [variants].
 */
@Composable
fun ExerciseHistoryCard(store: GymStore, exerciseId: UUID, variants: List<Variant>) {
    val state by store.state.collectAsState()
    val history =
        remember(variants, state.snapshot.sessions) {
            state.snapshot.sessions.exerciseHistory(variants)
        }
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }
    var showAll by remember { mutableStateOf(false) }

    GymSectionCard(
        header = stringResource(R.string.exercises_history),
        contentPadding = PaddingValues(0.dp),
    ) {
        if (history.isEmpty()) {
            Text(
                text = stringResource(R.string.exercises_history_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(16.dp),
            )
        }
        history.take(RECENT_COUNT).forEach { entry ->
            ExerciseHistoryRow(entry, state.snapshot, variants) { openedSession = entry.session }
        }
        if (history.size > RECENT_COUNT) {
            GymListRow(
                title = stringResource(R.string.exercises_history_show_all, history.size),
                titleColor = MaterialTheme.colorScheme.primary,
                onClick = { showAll = true },
            )
        }
    }

    if (showAll) {
        ExerciseHistorySheet(
            store = store,
            exerciseId = exerciseId,
            initialVariantId = variants.singleOrNull()?.id,
            onDismiss = { showAll = false },
        )
    }
    openedSession?.let { session ->
        SessionDetailSheet(store = store, session = session, onDismiss = { openedSession = null })
    }
}

/** Every workout with an exercise, newest first and grouped by month. */
@Composable
fun ExerciseHistorySheet(
    store: GymStore,
    exerciseId: UUID,
    initialVariantId: UUID?,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val isGerman = AppFormatting.isGermanLocale()
    val variants = state.snapshot.variants.filter { it.exerciseId == exerciseId }
    val history =
        remember(variants, state.snapshot.sessions) {
            state.snapshot.sessions.exerciseHistory(variants)
        }
    val usedVariants = variants.filter { variant -> history.any { it.variantId == variant.id } }
    var selectedVariantId by remember { mutableStateOf(initialVariantId) }
    val selected =
        usedVariants.firstOrNull { it.id == selectedVariantId } ?: usedVariants.singleOrNull()
    val shown = history.filter { selected == null || it.variantId == selected.id }
    val zone = ZoneId.systemDefault()
    val months = shown.groupBy { YearMonth.from(it.session.startedAt.atZone(zone)) }
    val locale = LocalConfiguration.current.locales[0]
    val monthFormatter = DateTimeFormatter.ofPattern("LLLL yyyy", locale)
    val dayFormatter = DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withZone(zone)
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }

    GymFullScreenSheet(
        title = stringResource(R.string.exercises_history),
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (usedVariants.size > 1) {
                item {
                    GymSectionCard(
                        contentPadding = PaddingValues(0.dp),
                        footer =
                            stringResource(R.string.exercises_history_best_hint).takeIf {
                                selected == null
                            },
                    ) {
                        GymPickerRow(
                            label = stringResource(R.string.exercises_variant),
                            options = listOf(null) + usedVariants,
                            selected = selected,
                            name = { variant ->
                                variant?.let {
                                    state.snapshot.distinctVariantName(it, usedVariants, isGerman)
                                } ?: stringResource(R.string.exercises_history_all_variants)
                            },
                            onSelect = { selectedVariantId = it?.id },
                        )
                    }
                }
            }
            val best = shown.firstOrNull { it.bestSet != null }?.takeIf { selected != null }
            best?.bestSet?.let { set ->
                item {
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        GymListRow(
                            title =
                                AppFormatting.formatLoggedSet(
                                    set,
                                    selected?.weightKind ?: WeightKind.absolute,
                                    state.snapshot.weightUnitForGym(best.session.gymId),
                                ),
                            subtitle =
                                stringResource(
                                    R.string.exercises_history_best_date,
                                    dayFormatter.format(best.session.startedAt),
                                ),
                        )
                    }
                }
            }
            items(months.entries.toList(), key = { it.key.toString() }) { (month, entries) ->
                GymSectionCard(
                    header = month.format(monthFormatter),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    entries.forEach { entry ->
                        ExerciseHistoryRow(entry, state.snapshot, usedVariants) {
                            openedSession = entry.session
                        }
                    }
                }
            }
            if (shown.isEmpty()) {
                item {
                    Text(
                        text = stringResource(R.string.exercises_history_empty),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }

    openedSession?.let { session ->
        SessionDetailSheet(store = store, session = session, onDismiss = { openedSession = null })
    }
}

/** One workout: training day and date, all working sets, and which variant was used where. */
@Composable
private fun ExerciseHistoryRow(
    entry: ExerciseHistoryEntry,
    snapshot: GymDataSnapshot,
    variants: List<Variant>,
    onClick: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val dateFormatter =
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    val variant = variants.firstOrNull { it.id == entry.variantId }
    val gymName = snapshot.gyms.firstOrNull { it.id == entry.session.gymId }?.name
    val place =
        listOfNotNull(
            variant?.takeIf { variants.size > 1 }?.let { AppFormatting.variantName(it, isGerman) },
            gymName,
        )
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .clickable(role = Role.Button, onClick = onClick)
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            // The exercises done before explain different values, so the day is named.
            Text(
                text =
                    "${workoutTitle(entry.session, snapshot)} · " +
                        dateFormatter.format(entry.session.startedAt),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text =
                    AppFormatting.formatSets(
                        entry.sets,
                        variant?.weightKind ?: WeightKind.absolute,
                        snapshot.weightUnitForGym(entry.session.gymId),
                    ),
                style = MaterialTheme.typography.bodyLarge,
            )
            if (place.isNotEmpty()) {
                Text(
                    text = place.joinToString(" · "),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (entry.bestSet != null) {
                GymTagPill(
                    text = stringResource(R.string.exercises_history_best),
                    containerColor = MaterialTheme.colorScheme.tertiaryContainer,
                    contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
                )
            }
        }
        GymChevron()
    }
}
