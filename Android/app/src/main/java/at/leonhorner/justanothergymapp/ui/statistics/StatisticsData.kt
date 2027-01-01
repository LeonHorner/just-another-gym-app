package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import at.leonhorner.justanothergymapp.core.statistics.ExerciseOverview
import at.leonhorner.justanothergymapp.core.statistics.StagnatingVariant
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.VariantTrend
import at.leonhorner.justanothergymapp.core.statistics.exerciseOverview
import at.leonhorner.justanothergymapp.core.statistics.variantTrends
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStoreState
import java.time.Instant
import java.util.UUID

/** Variants without progress, as the suggestions of a workout see it. */
fun GymStoreState.stagnatingVariants(): List<StagnatingVariant> =
    StatisticsEngine.stagnatingVariants(
        variants = snapshot.variants,
        sessions = snapshot.sessions,
        currentTrainingDays = activePlan?.latestVersion?.days.orEmpty(),
        // Without suggestions nothing starts heavier, so the stagnation is shown.
        options =
            if (suggestsWeights) progressionOptions
            else ProgressionOptions(startsAtBestSet = false),
    )

fun GymStoreState.variantTrends(now: Instant): List<VariantTrend> =
    StatisticsEngine.variantTrends(snapshot.variants, snapshot.sessions, now)

fun GymStoreState.exerciseOverview(
    stagnating: List<StagnatingVariant>,
    now: Instant,
): ExerciseOverview =
    StatisticsEngine.exerciseOverview(
        trends = variantTrends(now),
        variants = snapshot.variants,
        sessions = snapshot.sessions,
        trainingDays = activePlan?.latestVersion?.days.orEmpty(),
        pinnedVariantIds = pinnedVariantIds,
        stagnating = stagnating,
    )

@Composable
fun GymDataSnapshot.exerciseName(id: UUID?): String =
    exercises.firstOrNull { it.id == id }?.name ?: stringResource(R.string.stats_exercise_fallback)

@Composable
fun GymDataSnapshot.variantTitle(variant: Variant): String =
    "${exerciseName(variant.exerciseId)} · ${
        AppFormatting.variantName(variant, AppFormatting.isGermanLocale())
    }"
