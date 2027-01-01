package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.FormatListBulleted
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutState
import at.leonhorner.justanothergymapp.training.RestTimerController
import at.leonhorner.justanothergymapp.training.SetInputRules
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.UndoBanner
import at.leonhorner.justanothergymapp.ui.components.gymTopBarColors
import at.leonhorner.justanothergymapp.ui.exercises.rememberMainImages
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.delay

/**
 * The running workout. Arranges the strip of exercises, their pages, the rest timer and the main
 * button; [ActiveWorkoutDialogs] shows everything they open.
 */
@Composable
fun ActiveWorkoutScreen(
    controller: ActiveWorkoutController,
    restTimer: RestTimerController,
    store: GymStore,
    darkTheme: Boolean = isSystemInDarkTheme(),
    onStartRest: () -> Unit,
    onMinimize: () -> Unit,
    onFinish: () -> Unit,
    onDiscard: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val timerSnap by restTimer.snapshot.collectAsState()
    val storeState by store.state.collectAsState()
    val weightUnit = storeState.snapshot.weightUnitForGym(workout.gymId)
    val isGerman = AppFormatting.isGermanLocale()
    val reduceMotion = rememberReduceMotion()

    val dialogs = remember { ActiveWorkoutDialogState() }
    val exerciseNames =
        remember(storeState.snapshot.exercises) {
            storeState.snapshot.exercises.associate { it.id to it.name }
        }

    /** Logs a set, or asks for the values that are still missing. */
    fun checkOff(exerciseIndex: Int, setIndex: Int) {
        val item = workout.exercises.getOrNull(exerciseIndex) ?: return
        val row = item.sets.getOrNull(setIndex) ?: return
        val kind =
            storeState.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
                ?: WeightKind.absolute
        val problem =
            SetInputRules.problem(
                row.weight ?: row.suggestedWeight,
                row.reps ?: row.suggestedReps,
                kind,
            )
        if (!row.isCompleted && problem != null) {
            dialogs.editingSetTarget = exerciseIndex to setIndex
        } else {
            controller.toggleCheckOff(exerciseIndex, setIndex, store)
        }
    }

    fun useVariant(exerciseIndex: Int, variantId: UUID, includesLoggedSets: Boolean) {
        if (includesLoggedSets) {
            controller.selectVariant(exerciseIndex, variantId, store)
        } else {
            controller.continueWithVariant(exerciseIndex, variantId, store)
        }
    }

    /** Asks first when sets were already logged with another variant. */
    fun chooseVariant(exerciseIndex: Int, variantId: UUID) {
        val item = workout.exercises.getOrNull(exerciseIndex) ?: return
        when {
            item.variantId == variantId -> Unit
            item.variantId != null && item.hasLoggedSets ->
                dialogs.pendingVariantSwitch = exerciseIndex to variantId
            else -> useVariant(exerciseIndex, variantId, includesLoggedSets = true)
        }
    }

    val pageCount = workout.exercises.size.coerceAtLeast(1)
    val pagerState =
        rememberPagerState(
            initialPage = workout.selectedExerciseIndex.coerceIn(0, pageCount - 1),
            pageCount = { workout.exercises.size },
        )

    // Keep HorizontalPager and controller.selectedExerciseIndex bi-directionally synchronized.
    val exerciseIds = workout.exercises.map { it.id }
    var pagedIds by remember { mutableStateOf(exerciseIds) }
    LaunchedEffect(workout.selectedExerciseIndex, exerciseIds) {
        val isSameList = pagedIds == exerciseIds
        pagedIds = exerciseIds
        if (exerciseIds.isEmpty()) return@LaunchedEffect
        val target = workout.selectedExerciseIndex.coerceIn(0, exerciseIds.lastIndex)
        val isHalfway = !pagerState.isScrollInProgress && pagerState.currentPageOffsetFraction != 0f
        if (pagerState.targetPage == target && !isHalfway) return@LaunchedEffect
        // After removing or reordering the same exercise only has a new page number, so nothing
        // should slide.
        if (isSameList && !reduceMotion) pagerState.animateScrollToPage(target)
        else pagerState.scrollToPage(target)
    }
    // The target page, because the current page also changes for every exercise passed on the way
    // to a distant one.
    LaunchedEffect(pagerState.targetPage) {
        if (
            workout.exercises.isNotEmpty() && pagerState.targetPage != workout.selectedExerciseIndex
        ) {
            controller.selectExercise(pagerState.targetPage)
        }
    }

    val completedBg =
        if (darkTheme) GymThemeTokens.CompletedRowDark else GymThemeTokens.CompletedRowLight
    val completedFg =
        if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            WorkoutTopBar(
                workout = workout,
                now = controller.now,
                onMinimize = onMinimize,
                onShowOverview = { dialogs.showOverviewSheet = true },
            )
        },
        bottomBar = {
            Column(
                modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 8.dp)
            ) {
                if (workout.undoDeletedSet != null) {
                    UndoBanner(
                        message = stringResource(R.string.workout_set_deleted),
                        onUndo = { controller.restoreDeletedSet(store) },
                        onDismiss = controller::dismissUndo,
                    )
                } else if (workout.undoRemovedExercise != null) {
                    UndoBanner(
                        message = stringResource(R.string.workout_exercise_removed),
                        onUndo = controller::restoreRemovedExercise,
                        onDismiss = controller::dismissUndo,
                    )
                }

                RestTimerBar(
                    snapshot = timerSnap,
                    // Offered after the first logged set so that a skipped rest can be started
                    // again.
                    manualRestSeconds =
                        workout.currentExercise?.restSeconds?.takeIf {
                            workout.hasLoggedSet && it > 0
                        },
                    onStart = onStartRest,
                    onAdjust = restTimer::adjust,
                    onDismiss = restTimer::cancelAndDismiss,
                )

                WorkoutMainButton(
                    controller = controller,
                    workout = workout,
                    storeState = storeState,
                    weightUnit = weightUnit,
                    onCheckOff = ::checkOff,
                    onEditSet = { exerciseIndex, setIndex ->
                        dialogs.editingSetTarget = exerciseIndex to setIndex
                    },
                    onFinish = { dialogs.showFinishSheet = true },
                )
            }
        },
    ) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            if (workout.exercises.isNotEmpty()) {
                ExercisePillStrip(
                    controller = controller,
                    exerciseNames = exerciseNames,
                    variantLabel = { storeState.variantLabel(it, isGerman) },
                    mediaStorage = store.mediaStorage,
                    mainImages = rememberMainImages(store),
                    completedBackground = completedBg,
                    completedForeground = completedFg,
                    onSelect = controller::selectExercise,
                    onRemove = controller::removeExercise,
                    onLinkSuperset = { dialogs.supersetIndex = it },
                    onAddExercise = { dialogs.showAddExerciseSheet = true },
                )

                HorizontalPager(
                    state = pagerState,
                    key = { workout.exercises.getOrNull(it)?.id ?: it },
                    modifier = Modifier.weight(1f),
                ) { pageIdx ->
                    val item = workout.exercises.getOrNull(pageIdx) ?: return@HorizontalPager
                    ExercisePage(
                        pageIdx = pageIdx,
                        item = item,
                        controller = controller,
                        workout = workout,
                        store = store,
                        storeState = storeState,
                        dialogs = dialogs,
                        darkTheme = darkTheme,
                        onCheckOff = ::checkOff,
                        onChooseVariant = ::chooseVariant,
                    )
                }
            } else {
                // Free workout with no exercises yet
                GymEmptyStateCard(
                    icon = Icons.Filled.FitnessCenter,
                    title = stringResource(R.string.session_free_title),
                    subtitle = stringResource(R.string.workout_free_empty),
                    actionLabel = stringResource(R.string.plans_add_exercise),
                    onAction = { dialogs.showAddExerciseSheet = true },
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }

    ActiveWorkoutDialogs(
        dialogs = dialogs,
        controller = controller,
        workout = workout,
        store = store,
        storeState = storeState,
        darkTheme = darkTheme,
        onChooseVariant = ::chooseVariant,
        onUseVariant = ::useVariant,
        onFinish = onFinish,
        onDiscard = onDiscard,
    )
}

/** Title, elapsed time and progress of the workout. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WorkoutTopBar(
    workout: ActiveWorkoutState,
    now: () -> Instant,
    onMinimize: () -> Unit,
    onShowOverview: () -> Unit,
) {
    var elapsedSeconds by remember {
        mutableIntStateOf(
            Duration.between(workout.startedAt, now()).seconds.toInt().coerceAtLeast(0)
        )
    }
    LaunchedEffect(workout.startedAt) {
        while (true) {
            elapsedSeconds =
                Duration.between(workout.startedAt, now()).seconds.toInt().coerceAtLeast(0)
            delay(1000L)
        }
    }

    TopAppBar(
        title = {
            BarFontScale {
                Column {
                    Text(
                        text = workout.title,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text =
                            "${AppFormatting.formatCountdown(elapsedSeconds)} · ${
                                stringResource(R.string.notif_sets_progress, workout.completedWorkingSetCount, workout.totalWorkingSetCount)
                            }",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        },
        navigationIcon = {
            IconButton(onClick = onMinimize) {
                Icon(
                    Icons.Filled.KeyboardArrowDown,
                    contentDescription = stringResource(R.string.workout_minimize),
                )
            }
        },
        actions = {
            IconButton(onClick = onShowOverview) {
                Icon(
                    Icons.AutoMirrored.Filled.FormatListBulleted,
                    contentDescription = stringResource(R.string.workout_overview_title),
                )
            }
        },
        colors = gymTopBarColors(),
    )
}
