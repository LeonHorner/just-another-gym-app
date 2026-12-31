package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.statistics.PlannedMuscle
import at.leonhorner.justanothergymapp.core.statistics.plannedMuscles
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.exercises.MuscleFigures
import at.leonhorner.justanothergymapp.ui.exercises.MuscleSwatch
import at.leonhorner.justanothergymapp.ui.exercises.secondaryMuscleColor
import at.leonhorner.justanothergymapp.ui.statistics.MuscleVolumeBar
import at.leonhorner.justanothergymapp.ui.statistics.setCountText
import java.util.UUID

/** The opened muscle overview. Without [dayId] it starts with the whole plan. */
data class PlanMusclesPage(val version: PlanVersion, val dayId: UUID?)

/** Which muscle groups a plan and each of its days train, with the planned working sets. */
@Composable
fun PlanMusclesSheet(page: PlanMusclesPage, exercises: List<Exercise>, onDismiss: () -> Unit) {
    var dayId by remember(page) { mutableStateOf(page.dayId) }
    val days = page.version.days
    val day = days.firstOrNull { it.id == dayId }
    val muscles =
        remember(page, day, exercises) {
            day?.plannedMuscles(exercises) ?: page.version.plannedMuscles(exercises)
        }

    GymFullScreenSheet(
        title = stringResource(R.string.exercises_muscles),
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // A single day is the whole plan.
            if (days.size > 1) {
                item(key = "scope") {
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        ScopeChip(stringResource(R.string.plans_whole), dayId == null) {
                            dayId = null
                        }
                        days.forEach { ScopeChip(it.name, it.id == dayId) { dayId = it.id } }
                    }
                }
            }
            if (muscles.isEmpty()) {
                item(key = "empty") {
                    Text(
                        stringResource(R.string.plans_muscles_empty),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            } else {
                // A day is not meant to train everything, so only the plan names what is missing.
                item(key = "figure") { FigureCard(muscles, showsMissing = day == null) }
                item(key = "sets") { SetsCard(muscles) }
            }
        }
    }
}

@Composable
private fun ScopeChip(title: String, isSelected: Boolean, onClick: () -> Unit) {
    val requester = remember { BringIntoViewRequester() }
    // The opened day can be outside of the screen.
    LaunchedEffect(Unit) { if (isSelected) requester.bringIntoView() }
    GymFilterChip(
        selected = isSelected,
        onClick = onClick,
        label = { Text(title) },
        modifier = Modifier.bringIntoViewRequester(requester),
    )
}

@Composable
private fun FigureCard(muscles: List<PlannedMuscle>, showsMissing: Boolean) {
    val missing = MuscleCatalog.missing(muscles)
    GymSectionCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            MuscleFigures(
                primary = muscles.names(isPrimary = true),
                secondary = muscles.names(isPrimary = false),
                modifier = Modifier.fillMaxWidth(),
            )
            if (showsMissing && missing.isNotEmpty()) {
                Text(
                    stringResource(R.string.plans_muscles_missing, localizedNames(missing)),
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
    }
}

@Composable
private fun SetsCard(muscles: List<PlannedMuscle>) {
    val most = muscles.maxOf { it.workingSets }
    GymSectionCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SetsGroup(
                stringResource(R.string.exercises_primary_muscles),
                muscles.filter { it.isPrimary },
                most,
                MaterialTheme.colorScheme.primary,
            )
            SetsGroup(
                stringResource(R.string.exercises_secondary_muscles),
                muscles.filter { !it.isPrimary },
                most,
                secondaryMuscleColor(),
            )
            Text(
                stringResource(R.string.plans_muscles_counting),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SetsGroup(title: String, muscles: List<PlannedMuscle>, most: Double, color: Color) {
    if (muscles.isEmpty()) return
    val isGerman = AppFormatting.isGermanLocale()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        MuscleSwatch(color)
        Text(
            title,
            style = MaterialTheme.typography.titleSmall,
            modifier = Modifier.semantics { heading() },
        )
    }
    muscles.forEach { muscle ->
        Column(
            modifier = Modifier.semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            // The sets move below the muscle when both do not fit.
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    AppFormatting.localizedMuscle(muscle.muscle, isGerman),
                    style =
                        MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                    modifier = Modifier.padding(end = 8.dp),
                )
                Text(
                    setCountText(muscle.workingSets),
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            MuscleVolumeBar((muscle.workingSets / most).toFloat(), color)
        }
    }
}

/** Row with a small figure that opens the muscles of a plan or of one of its days. */
@Composable
fun PlanMusclesRow(
    muscles: List<PlannedMuscle>,
    summary: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    GymListRow(
        title = stringResource(R.string.exercises_muscles),
        subtitle = summary,
        onClick = onClick,
        leading = {
            MuscleFigures(
                primary = muscles.names(isPrimary = true),
                secondary = muscles.names(isPrimary = false),
                modifier = Modifier.width(56.dp),
                isThumbnail = true,
            )
        },
        modifier = modifier,
    )
}

@Composable
fun planMusclesSummary(muscles: List<PlannedMuscle>): String {
    val total = MuscleCatalog.all.size
    return stringResource(
        R.string.plans_muscles_covered,
        total - MuscleCatalog.missing(muscles).size,
        total,
    )
}

/** The primary muscles of a day, or all of them if it has none. */
@Composable
fun dayMusclesSummary(muscles: List<PlannedMuscle>): String =
    localizedNames(muscles.names(isPrimary = true).ifEmpty { muscles.map { it.muscle } })

private fun List<PlannedMuscle>.names(isPrimary: Boolean): List<String> = filter {
    it.isPrimary == isPrimary
}
    .map { it.muscle }

@Composable
private fun localizedNames(muscles: List<String>): String {
    val isGerman = AppFormatting.isGermanLocale()
    return muscles.joinToString(", ") { AppFormatting.localizedMuscle(it, isGerman) }
}
