package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.TrendingUp
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.statistics.ExerciseSummary
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummary
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.training.CompletedWorkout
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightEditorSheet
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.bodyweight.WorkoutEnergyLine
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.health.HealthExportNotice
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import kotlinx.coroutines.launch

/** Celebrates a finished workout and shows its key figures and improvements. */
@Composable
fun WorkoutCompleteScreen(
    workout: CompletedWorkout,
    store: GymStore,
    health: HealthSync?,
    darkTheme: Boolean,
    onDone: () -> Unit,
) {
    val state by store.state.collectAsState()
    val haptics = LocalHapticFeedback.current
    val improvedColor =
        if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight
    val improvedBackground =
        if (darkTheme) GymThemeTokens.CompletedRowDark else GymThemeTokens.CompletedRowLight
    val summary = workout.summary
    var isLoggingWeight by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { haptics.performHapticFeedback(HapticFeedbackType.LongPress) }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            Button(
                onClick = onDone,
                modifier =
                    Modifier.fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(16.dp)
                        .heightIn(min = 52.dp),
            ) {
                Text(stringResource(R.string.common_done), fontWeight = FontWeight.SemiBold)
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    CompletionCheckmark()
                    Text(
                        text = stringResource(R.string.summary_title),
                        style =
                            MaterialTheme.typography.headlineMedium.copy(
                                fontWeight = FontWeight.Bold
                            ),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(
                        text = workout.title,
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                    )
                    val improvedCount = summary.improvedExerciseCount
                    if (improvedCount > 0) {
                        IconLabel(
                            icon = Icons.AutoMirrored.Filled.TrendingUp,
                            text =
                                pluralStringResource(
                                    R.plurals.summary_improved_exercises,
                                    improvedCount,
                                    improvedCount,
                                ),
                            color = improvedColor,
                            modifier =
                                Modifier.background(improvedBackground, CircleShape)
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                        )
                    }
                }
            }
            item {
                KeyFigures(summary, workout.weightUnit) {
                    if (LocalTracksBodyWeight.current) {
                        WorkoutEnergyLine(
                            startedAt = workout.startedAt,
                            durationSeconds = summary.durationSeconds,
                            bodyWeights = state.snapshot.bodyWeights,
                            unit = state.weightUnit,
                            onLogWeight = { isLoggingWeight = true },
                        )
                    }
                }
            }
            workout.planUpdate?.let { update ->
                item { PlanUpdateCard(update, workout.startedAt, store) }
            }
            if (health != null) {
                item { HealthExportNotice(health) }
            }
            item {
                Text(
                    text = stringResource(R.string.tab_exercises),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(top = 4.dp).semantics { heading() },
                )
            }
            items(summary.exercises, key = { it.variantId }) { entry ->
                val variant = state.snapshot.variants.firstOrNull { it.id == entry.variantId }
                val name =
                    state.snapshot.exercises.firstOrNull { it.id == variant?.exerciseId }?.name
                        ?: "—"
                ExerciseSummaryCard(entry, name, variant, workout.weightUnit, improvedColor)
            }
        }
    }

    if (isLoggingWeight) {
        BodyWeightEditorSheet(store, entry = null, onDismiss = { isLoggingWeight = false })
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun KeyFigures(summary: WorkoutSummary, unit: WeightUnit, energy: @Composable () -> Unit) {
    GymSectionCard {
        // Wraps instead of cutting off values at large font sizes.
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            KeyFigure(
                stringResource(R.string.summary_duration),
                AppFormatting.formatDuration(summary.durationSeconds),
            )
            KeyFigure(stringResource(R.string.summary_working_sets), "${summary.workingSetCount}")
            KeyFigure(
                stringResource(R.string.summary_volume),
                AppFormatting.formatVolume(summary.tonnage, unit),
            )
        }
        energy()
    }
}

@Composable
private fun KeyFigure(label: String, value: String) {
    Column(modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Text(value, style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold))
        Text(
            label,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun ExerciseSummaryCard(
    entry: ExerciseSummary,
    name: String,
    variant: Variant?,
    unit: WeightUnit,
    improvedColor: Color,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val kind = variant?.weightKind ?: WeightKind.absolute
    GymSectionCard(modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                name,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
            )
            if (!variant?.equipment.isNullOrBlank()) {
                Text(
                    text = AppFormatting.localizedEquipment(variant!!.equipment, isGerman),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text(
                text =
                    entry.workingSets.joinToString(" · ") {
                        AppFormatting.formatSetCompact(it, kind, unit)
                    },
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            entry.improvements.forEach { improvement ->
                IconLabel(
                    icon =
                        if (improvement.isRecord) Icons.Filled.EmojiEvents
                        else Icons.AutoMirrored.Filled.TrendingUp,
                    text = AppFormatting.improvementText(improvement, kind, unit, isGerman),
                    color = improvedColor,
                )
            }
            if (!entry.hasPreviousSession) {
                Text(
                    text = stringResource(R.string.summary_first_time),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun IconLabel(
    icon: ImageVector,
    text: String,
    color: Color,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(
            text,
            style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
            color = color,
        )
    }
}

private const val RAY_COUNT = 12
private const val RAY_MILLIS = 800

/** Checkmark that springs in with a short burst. Without animations it is simply shown. */
@Composable
private fun CompletionCheckmark() {
    val reduceMotion = rememberReduceMotion()
    val scale = remember { Animatable(if (reduceMotion) 1f else 0.3f) }
    val burst = remember { Animatable(if (reduceMotion) 1f else 0f) }
    val rayColors = listOf(GymThemeTokens.SolidGreen, MaterialTheme.colorScheme.primary)

    LaunchedEffect(Unit) {
        if (reduceMotion) return@LaunchedEffect
        launch {
            scale.animateTo(1f, spring(Spring.DampingRatioMediumBouncy, Spring.StiffnessMediumLow))
        }
        burst.animateTo(1f, tween(RAY_MILLIS, delayMillis = 150, easing = LinearOutSlowInEasing))
    }

    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(140.dp)) {
        Canvas(Modifier.fillMaxSize()) {
            val progress = burst.value
            if (progress > 0f && progress < 1f) {
                val distance = size.minDimension * (0.28f + 0.17f * progress)
                repeat(RAY_COUNT) { index ->
                    rotate(degrees = 360f * index / RAY_COUNT) {
                        drawLine(
                            color = rayColors[index % rayColors.size].copy(alpha = 1f - progress),
                            start = Offset(center.x, center.y - distance),
                            end = Offset(center.x, center.y - distance - 10.dp.toPx()),
                            strokeWidth = 5.dp.toPx(),
                            cap = StrokeCap.Round,
                        )
                    }
                }
            }
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier =
                Modifier.graphicsLayer {
                        scaleX = scale.value
                        scaleY = scale.value
                    }
                    .size(88.dp)
                    .background(GymThemeTokens.SolidGreen, CircleShape),
        ) {
            Icon(
                Icons.Filled.Check,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(56.dp),
            )
        }
    }
}
