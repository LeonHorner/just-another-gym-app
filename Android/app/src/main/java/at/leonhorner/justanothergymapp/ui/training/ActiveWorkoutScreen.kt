package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.FormatListBulleted
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.VariantResolver
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.plateSetFor
import at.leonhorner.justanothergymapp.core.model.usesPlateCalculator
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.RestTimerController
import at.leonhorner.justanothergymapp.training.SetInputRules
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.UndoBanner
import at.leonhorner.justanothergymapp.ui.components.gymTopBarColors
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.Duration
import java.util.UUID
import kotlinx.coroutines.delay

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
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
    val gym = storeState.snapshot.gyms.firstOrNull { it.id == workout.gymId }
    val isGerman = AppFormatting.isGermanLocale()
    val reduceMotion = rememberReduceMotion()

    var elapsedSeconds by remember {
        mutableIntStateOf(
            Duration.between(workout.startedAt, controller.now()).seconds.toInt().coerceAtLeast(0)
        )
    }
    LaunchedEffect(workout.startedAt) {
        while (true) {
            elapsedSeconds =
                Duration.between(workout.startedAt, controller.now())
                    .seconds
                    .toInt()
                    .coerceAtLeast(0)
            delay(1000L)
        }
    }

    var showOverviewSheet by remember { mutableStateOf(false) }
    var substitutingIndex by remember { mutableStateOf<Int?>(null) }
    var showAddExerciseSheet by remember { mutableStateOf(false) }
    var showFinishSheet by remember { mutableStateOf(false) }
    var supersetIndex by remember { mutableStateOf<Int?>(null) }
    var detailExerciseIndex by remember { mutableStateOf<Int?>(null) }
    var editingSetTarget by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var plateSetVariantId by remember { mutableStateOf<UUID?>(null) }
    var settingsVariantId by remember { mutableStateOf<UUID?>(null) }
    var noteEditingIndex by remember { mutableStateOf<Int?>(null) }
    var targetEditingIndex by remember { mutableStateOf<Int?>(null) }
    var noteDraft by remember { mutableStateOf("") }
    var createVariantForExercise by remember { mutableStateOf<Pair<Int, UUID>?>(null) }
    /** Exercise index and variant id waiting for the decision about the sets already logged. */
    var pendingVariantSwitch by remember { mutableStateOf<Pair<Int, UUID>?>(null) }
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
            editingSetTarget = exerciseIndex to setIndex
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
                pendingVariantSwitch = exerciseIndex to variantId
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
    val warningBg = if (darkTheme) GymThemeTokens.WarningBgDark else GymThemeTokens.WarningBgLight
    val warningFg =
        if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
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
                    IconButton(onClick = { showOverviewSheet = true }) {
                        Icon(
                            Icons.AutoMirrored.Filled.FormatListBulleted,
                            contentDescription = stringResource(R.string.workout_overview_title),
                        )
                    }
                },
                colors = gymTopBarColors(),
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

                if (workout.allPlannedSetsCompleted) {
                    PrimaryWorkoutButton(
                        icon = Icons.Filled.Flag,
                        label = stringResource(R.string.workout_finish_button),
                        onClick = { showFinishSheet = true },
                    )
                } else {
                    val exerciseIndex = workout.selectedExerciseIndex
                    // Indices come from the drawn state, because the controller can already be one
                    // step ahead.
                    val setIndex =
                        workout.currentExercise?.takeUnless { it.isSkipped }?.nextUnloggedSetIndex
                    val nextExerciseIndex = workout.nextOpenExerciseIndex(exerciseIndex)
                    if (setIndex == null && nextExerciseIndex != null) {
                        PrimaryWorkoutButton(
                            icon = Icons.AutoMirrored.Filled.ArrowForward,
                            label =
                                stringResource(
                                    R.string.workout_continue_to,
                                    exerciseNames[workout.exercises[nextExerciseIndex].exerciseId]
                                        ?: "—",
                                ),
                            onClick = { controller.selectExercise(nextExerciseIndex) },
                        )
                    } else if (
                        setIndex != null && controller.isSetCheckOffEnabled(exerciseIndex, setIndex)
                    ) {
                        val item = workout.exercises[exerciseIndex]
                        val row = item.sets[setIndex]
                        val kind =
                            storeState.snapshot.variants
                                .firstOrNull { it.id == item.variantId }
                                ?.weightKind
                        if (
                            row.weight == null &&
                                row.suggestedWeight == null &&
                                kind != WeightKind.bodyweight
                        ) {
                            // Without a weight the set would not count for the next suggestion.
                            PrimaryWorkoutButton(
                                icon = Icons.Filled.Edit,
                                label = stringResource(R.string.workout_enter_weight),
                                onClick = { editingSetTarget = exerciseIndex to setIndex },
                            )
                        } else {
                            PrimaryWorkoutButton(
                                icon = Icons.Filled.Check,
                                label = checkOffLabel(item, setIndex, storeState, weightUnit),
                                onClick = { checkOff(exerciseIndex, setIndex) },
                            )
                        }
                    }
                }
            }
        },
    ) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            if (workout.exercises.isNotEmpty()) {
                ExercisePillStrip(
                    controller = controller,
                    exerciseNames = exerciseNames,
                    variantLabel = { storeState.variantLabel(it, isGerman) },
                    completedBackground = completedBg,
                    completedForeground = completedFg,
                    onSelect = controller::selectExercise,
                    onRemove = controller::removeExercise,
                    onLinkSuperset = { supersetIndex = it },
                    onAddExercise = { showAddExerciseSheet = true },
                )

                HorizontalPager(
                    state = pagerState,
                    key = { workout.exercises.getOrNull(it)?.id ?: it },
                    modifier = Modifier.weight(1f),
                ) { pageIdx ->
                    val item = workout.exercises.getOrNull(pageIdx) ?: return@HorizontalPager
                    val exercise =
                        storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }
                    val variant =
                        item.variantId?.let { vid ->
                            storeState.snapshot.variants.firstOrNull { it.id == vid }
                        }
                    val matchingVariants =
                        VariantResolver.matchingVariants(
                            item.exerciseId,
                            workout.gymId,
                            storeState.snapshot.variants,
                        )
                    val adoptableVariants =
                        workout.gymId
                            ?.let { gymId ->
                                VariantResolver.adoptableVariants(
                                    item.exerciseId,
                                    gymId,
                                    storeState.snapshot.variants,
                                )
                            }
                            .orEmpty()
                    val gymName =
                        workout.gymId?.let { gid ->
                            storeState.snapshot.gyms.firstOrNull { it.id == gid }?.name
                        }
                    // The variant in use can belong to another gym only.
                    val otherGymVariants = adoptableVariants.filter { it.id != item.variantId }
                    var showVariantMenu by remember { mutableStateOf(false) }
                    var showOtherGyms by remember { mutableStateOf(false) }
                    if (showOtherGyms) {
                        OtherGymVariantsDialog(
                            variants = otherGymVariants,
                            gyms = storeState.snapshot.gyms,
                            workoutGymName = gymName.orEmpty(),
                            onChoose = {
                                showOtherGyms = false
                                chooseVariant(pageIdx, it.id)
                            },
                            onDismiss = { showOtherGyms = false },
                        )
                    }

                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item {
                            GymSectionCard(onClick = { detailExerciseIndex = pageIdx }) {
                                Row(verticalAlignment = Alignment.Top) {
                                    ExerciseTitle(
                                        name = exercise?.name ?: "—",
                                        // The first line is level with the button.
                                        modifier = Modifier.weight(1f).padding(vertical = 10.dp),
                                    )
                                    ExerciseActionsMenu(
                                        isSkipped = item.isSkipped,
                                        onOpenDetails = { detailExerciseIndex = pageIdx },
                                        onLinkSuperset = { supersetIndex = pageIdx },
                                        onToggleSkip = { controller.toggleSkipExercise(pageIdx) },
                                        onSubstitute = { substitutingIndex = pageIdx },
                                        onRemove = { controller.removeExercise(pageIdx) },
                                    )
                                }
                                if (item.isSkipped) {
                                    GymTagPill(text = stringResource(R.string.workout_skipped))
                                }
                                Spacer(Modifier.height(4.dp))
                                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Box {
                                        FilledTonalButton(
                                            onClick = { showVariantMenu = true },
                                            contentPadding =
                                                PaddingValues(start = 16.dp, end = 10.dp),
                                        ) {
                                            Text(
                                                variant?.equipment?.let {
                                                    AppFormatting.localizedEquipment(
                                                        it,
                                                        isGerman,
                                                    )
                                                } ?: stringResource(R.string.workout_choose_variant)
                                            )
                                            Icon(
                                                Icons.Filled.UnfoldMore,
                                                contentDescription = null,
                                                modifier =
                                                    Modifier.padding(start = 4.dp).size(16.dp),
                                            )
                                        }
                                        DropdownMenu(
                                            expanded = showVariantMenu,
                                            onDismissRequest = { showVariantMenu = false },
                                        ) {
                                            matchingVariants.forEach { v ->
                                                DropdownMenuItem(
                                                    text = {
                                                        VariantMenuText(
                                                            v,
                                                            // Without a gym, all machines are
                                                            // listed.
                                                            gyms =
                                                                storeState.snapshot.gyms.takeIf {
                                                                    workout.gymId == null
                                                                },
                                                        )
                                                    },
                                                    onClick = {
                                                        showVariantMenu = false
                                                        chooseVariant(pageIdx, v.id)
                                                    },
                                                )
                                            }
                                            if (otherGymVariants.isNotEmpty()) {
                                                DropdownMenuItem(
                                                    text = {
                                                        Text(
                                                            stringResource(
                                                                R.string.workout_other_gyms
                                                            )
                                                        )
                                                    },
                                                    trailingIcon = {
                                                        Icon(
                                                            Icons.AutoMirrored.Filled
                                                                .KeyboardArrowRight,
                                                            contentDescription = null,
                                                        )
                                                    },
                                                    onClick = {
                                                        showVariantMenu = false
                                                        showOtherGyms = true
                                                    },
                                                )
                                            }
                                            DropdownMenuItem(
                                                text = {
                                                    Text(
                                                        if (gymName != null)
                                                            stringResource(
                                                                R.string.workout_create_variant_gym,
                                                                gymName,
                                                            )
                                                        else stringResource(R.string.variants_add)
                                                    )
                                                },
                                                leadingIcon = {
                                                    Icon(
                                                        Icons.Filled.Add,
                                                        contentDescription = null,
                                                    )
                                                },
                                                onClick = {
                                                    showVariantMenu = false
                                                    createVariantForExercise =
                                                        pageIdx to item.exerciseId
                                                },
                                            )
                                        }
                                    }
                                    TextButton(
                                        onClick = { targetEditingIndex = pageIdx },
                                        contentPadding = PaddingValues(horizontal = 4.dp),
                                    ) {
                                        Text(
                                            style = MaterialTheme.typography.labelMedium,
                                            text =
                                                stringResource(
                                                    R.string.workout_target_range,
                                                    AppFormatting.formatRepRange(item.repRange),
                                                ),
                                        )
                                    }
                                }

                                if (
                                    variant != null &&
                                        (variant.settings.isNotBlank() ||
                                            EquipmentCatalog.offersSettings(variant.equipment))
                                ) {
                                    MachineSettingsRow(
                                        settings = variant.settings,
                                        onEdit = { settingsVariantId = variant.id },
                                    )
                                }

                                val nextWeight =
                                    item.sets
                                        .firstOrNull {
                                            it.type == SetType.working && !it.isCompleted
                                        }
                                        ?.let { it.weight ?: it.suggestedWeight }
                                if (variant != null && gym != null && variant.usesPlateCalculator) {
                                    val nextSet =
                                        item.nextUnloggedSetIndex?.let(item.sets::get)
                                            ?: item.sets.lastOrNull { it.type == SetType.working }
                                    Spacer(Modifier.height(8.dp))
                                    PlateLoadButton(
                                        variant = variant,
                                        gym = gym,
                                        weight = nextSet?.let { it.weight ?: it.suggestedWeight },
                                        unit = weightUnit,
                                        darkTheme = darkTheme,
                                        onClick = { plateSetVariantId = variant.id },
                                    )
                                } else {
                                    variant?.machineLoadBreakdown(nextWeight)?.let { breakdown ->
                                        Spacer(Modifier.height(6.dp))
                                        GymTagPill(
                                            text =
                                                AppFormatting.formatMachineLoadCue(
                                                    breakdown,
                                                    weightUnit,
                                                    isGerman,
                                                )
                                        )
                                    }
                                }

                                if (storeState.suggestsWeights) {
                                    Spacer(Modifier.height(8.dp))
                                    // The reset suggestion names the reason itself.
                                    if (!item.suggestsReset) {
                                        Text(
                                            text =
                                                AppFormatting.rationaleText(
                                                    item.rationale,
                                                    isGerman,
                                                ),
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    } else {
                                        Surface(
                                            color = warningBg,
                                            shape = RoundedCornerShape(12.dp),
                                            modifier = Modifier.fillMaxWidth(),
                                        ) {
                                            val kind = variant?.weightKind ?: WeightKind.absolute
                                            val onApply = {
                                                controller.applyManualStagnationReset(
                                                    pageIdx,
                                                    store,
                                                )
                                            }
                                            val onKeep = { controller.dismissStagnation(pageIdx) }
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
                                }
                            }
                        }

                        if (variant == null) {
                            item {
                                MissingVariantCard(
                                    hasGym = workout.gymId != null,
                                    // Without a gym every variant matches, for example after the
                                    // chosen one was deleted.
                                    choices = matchingVariants + adoptableVariants,
                                    onChoose = { chooseVariant(pageIdx, it.id) },
                                    onCreate = {
                                        createVariantForExercise = pageIdx to item.exerciseId
                                    },
                                )
                            }
                        }

                        // Tabular set list
                        if (variant != null || item.sets.any { it.isCompleted })
                            item {
                                GymSectionCard {
                                    SetTable(
                                        item = item,
                                        weightKind = variant?.weightKind ?: WeightKind.absolute,
                                        weightUnit = weightUnit,
                                        showRir = storeState.showRIRColumn,
                                        completedForeground = completedFg,
                                        canCheckOff = {
                                            controller.isSetCheckOffEnabled(pageIdx, it)
                                        },
                                        onCheckOff = { checkOff(pageIdx, it) },
                                        onEditValues = { editingSetTarget = pageIdx to it },
                                        onAddWarmUp = { controller.addWarmUpSet(pageIdx, store) },
                                        onAddSet = { controller.addWorkingSet(pageIdx) },
                                        onRemoveSet = {
                                            controller.deleteLastOpenWorkingSet(pageIdx, store)
                                        },
                                    )
                                }
                            }

                        item {
                            GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                                GymListRow(
                                    title = stringResource(R.string.workout_note_button),
                                    subtitle = item.note,
                                    onClick = {
                                        noteDraft = item.note
                                        noteEditingIndex = pageIdx
                                    },
                                    leading = {
                                        Icon(
                                            Icons.Filled.EditNote,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.primary,
                                        )
                                    },
                                )
                            }
                        }
                    }
                }
            } else {
                // Free workout with no exercises yet
                GymEmptyStateCard(
                    icon = Icons.Filled.FitnessCenter,
                    title = stringResource(R.string.session_free_title),
                    subtitle = stringResource(R.string.workout_free_empty),
                    actionLabel = stringResource(R.string.plans_add_exercise),
                    onAction = { showAddExerciseSheet = true },
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }

    editingSetTarget?.let { (exIdx, setIdx) ->
        val item = workout.exercises.getOrNull(exIdx)
        val row = item?.sets?.getOrNull(setIdx)
        if (item != null && row != null) {
            val variant =
                item.variantId?.let { vid ->
                    storeState.snapshot.variants.firstOrNull { it.id == vid }
                }
            val isNextUnlogged =
                !row.isCompleted && controller.nextUnloggedSetIndex(exIdx) == setIdx
            SetInputBottomSheet(
                row = row,
                repRange = item.repRange,
                variant = variant,
                plateSet = variant?.let { gym?.plateSetFor(it.id) },
                darkTheme = darkTheme,
                weightUnit = weightUnit,
                showRIR = storeState.showRIRColumn,
                isNextUnlogged = isNextUnlogged,
                referenceWeight = controller.referenceWeight(exIdx, setIdx),
                bodyWeight =
                    BodyWeightLog.latest(storeState.snapshot.bodyWeights)?.weight.takeIf {
                        LocalTracksBodyWeight.current
                    },
                onSave = { w, r, rir, checkOff ->
                    controller.updateSet(
                        exIdx,
                        setIdx,
                        w,
                        r,
                        rir,
                        confirmCheckOff = checkOff,
                        store = store,
                    )
                },
                onDelete = { controller.deleteSet(exIdx, setIdx, store) },
                onDismiss = { editingSetTarget = null },
            )
        }
    }

    plateSetVariantId?.let { variantId ->
        if (gym != null) {
            PlateSetPickerSheet(
                store,
                gym,
                variantId,
                weightUnit,
                onDismiss = { plateSetVariantId = null },
            )
        }
    }

    settingsVariantId?.let { variantId ->
        val variant = storeState.snapshot.variants.firstOrNull { it.id == variantId }
        if (variant != null) {
            MachineSettingsDialog(
                variant = variant,
                exerciseName = exerciseNames[variant.exerciseId],
                isGerman = isGerman,
                onSave = { settings ->
                    store.saveSettings(variantId, settings)
                    settingsVariantId = null
                },
                onDismiss = { settingsVariantId = null },
            )
        }
    }

    detailExerciseIndex?.let { idx ->
        val item = workout.exercises.getOrNull(idx)
        val ex = item?.let { itItem ->
            storeState.snapshot.exercises.firstOrNull { it.id == itItem.exerciseId }
        }
        val variant =
            item?.variantId?.let { vid ->
                storeState.snapshot.variants.firstOrNull { it.id == vid }
            }
        if (item != null && ex != null) {
            ActiveExerciseDetailSheet(
                ex,
                variant,
                item,
                weightUnit,
                store,
                onDismiss = { detailExerciseIndex = null },
            )
        }
    }

    if (showOverviewSheet) {
        DayOverviewSheet(
            controller = controller,
            store = store,
            onAddExercise = {
                showOverviewSheet = false
                showAddExerciseSheet = true
            },
            onFinish = {
                showOverviewSheet = false
                showFinishSheet = true
            },
            onDismiss = { showOverviewSheet = false },
        )
    }

    substitutingIndex?.let { idx ->
        fun substitute(exerciseId: UUID) {
            controller.substituteExercise(idx, exerciseId, store)
            substitutingIndex = null
        }
        ExercisePickerSheet(
            title = stringResource(R.string.workout_substitute_title),
            exercises = storeState.snapshot.exercises,
            onPick = { substitute(it.id) },
            onCreateNew = { name -> substitute(store.saveExercise(Exercise(name = name)).id) },
            onDismiss = { substitutingIndex = null },
        )
    }

    if (showAddExerciseSheet) {
        ExercisePickerSheet(
            exercises = storeState.snapshot.exercises,
            onPick = { exercise ->
                controller.addExerciseToSession(exercise.id, store)
                showAddExerciseSheet = false
            },
            onCreateNew = { name ->
                controller.addExerciseToSession(store.saveExercise(Exercise(name = name)).id, store)
                showAddExerciseSheet = false
            },
            onDismiss = { showAddExerciseSheet = false },
        )
    }

    supersetIndex?.let { idx ->
        LinkSupersetSheet(
            controller = controller,
            currentIndex = idx,
            store = store,
            onAddExercise = {
                supersetIndex = null
                showAddExerciseSheet = true
            },
            onDismiss = { supersetIndex = null },
        )
    }

    noteEditingIndex?.let { idx ->
        AlertDialog(
            onDismissRequest = { noteEditingIndex = null },
            title = { Text(stringResource(R.string.workout_note_button)) },
            text = {
                OutlinedTextField(
                    value = noteDraft,
                    onValueChange = { noteDraft = it },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        controller.updateNote(idx, noteDraft)
                        noteEditingIndex = null
                    }
                ) {
                    Text(stringResource(R.string.common_save))
                }
            },
            dismissButton = {
                TextButton(onClick = { noteEditingIndex = null }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }

    targetEditingIndex?.let { idx ->
        workout.exercises.getOrNull(idx)?.let { item ->
            TargetDialog(
                item = item,
                onSave = { range, rest ->
                    controller.updateTarget(idx, range, rest, store)
                    targetEditingIndex = null
                },
                onDismiss = { targetEditingIndex = null },
            )
        }
    }

    createVariantForExercise?.let { (exIdx, exId) ->
        VariantEditorSheet(
            store = store,
            exerciseId = exId,
            existingVariant = null,
            defaultGymId = workout.gymId,
            onSaved = { saved -> chooseVariant(exIdx, saved.id) },
            onDismiss = { createVariantForExercise = null },
        )
    }

    pendingVariantSwitch?.let { (exIdx, variantId) ->
        val currentVariantId = workout.exercises.getOrNull(exIdx)?.variantId
        val equipment =
            storeState.snapshot.variants
                .firstOrNull { it.id == currentVariantId }
                ?.equipment
                .orEmpty()
        SwitchVariantDialog(
            currentEquipment = AppFormatting.localizedEquipment(equipment, isGerman),
            onSwitch = { includesLoggedSets ->
                pendingVariantSwitch = null
                useVariant(exIdx, variantId, includesLoggedSets)
            },
            onDismiss = { pendingVariantSwitch = null },
        )
    }

    if (workout.showsBreakNotice) {
        BreakNoticeSheet(controller = controller, store = store, snapshot = storeState.snapshot)
    }

    if (showFinishSheet) {
        FinishWorkoutSheet(
            controller = controller,
            onSave = {
                showFinishSheet = false
                onFinish()
            },
            onDiscard = {
                showFinishSheet = false
                onDiscard()
            },
            onDismiss = { showFinishSheet = false },
        )
    }
}

/** The one action that matters now, always at the same place within reach of the thumb. */
@Composable
private fun PrimaryWorkoutButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        modifier =
            Modifier.fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp)
                .heightIn(min = 56.dp),
    ) {
        Icon(icon, contentDescription = null)
        Spacer(Modifier.width(8.dp))
        Text(label, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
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

/** Takes the place of the sets until it is clear which equipment they belong to. */
@Composable
private fun MissingVariantCard(
    hasGym: Boolean,
    choices: List<Variant>,
    onChoose: (Variant) -> Unit,
    onCreate: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    GymSectionCard {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                stringResource(
                    if (hasGym) R.string.workout_missing_variant_gym_title
                    else R.string.workout_missing_variant_title
                ),
                style = MaterialTheme.typography.titleMedium,
            )
            Text(
                stringResource(R.string.workout_missing_variant_message),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            choices.forEach { variant ->
                FilledTonalButton(
                    onClick = { onChoose(variant) },
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                ) {
                    Text(
                        stringResource(
                            R.string.workout_adopt_variant,
                            AppFormatting.localizedEquipment(variant.equipment, isGerman),
                        )
                    )
                }
            }
            Button(onClick = onCreate, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                Icon(Icons.Filled.Add, contentDescription = null)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.variants_add))
            }
        }
    }
}

/** Names the set and its values, for example "Check off set 2 (70 kg × 8)". */
@Composable
private fun checkOffLabel(
    item: ActiveExerciseItem,
    setIndex: Int,
    state: GymStoreState,
    unit: WeightUnit,
): String {
    val row = item.sets[setIndex]
    val kind =
        state.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
            ?: WeightKind.absolute
    val weight = row.weight ?: row.suggestedWeight
    val values =
        listOfNotNull(
                weight
                    ?.takeIf { kind != WeightKind.bodyweight }
                    ?.let { AppFormatting.formatWeight(it, kind, unit) },
                (row.reps ?: row.suggestedReps)?.toString(),
            )
            .joinToString(" × ")
    if (values.isEmpty()) return stringResource(R.string.workout_log_set)
    if (row.type == SetType.warmUp) return stringResource(R.string.workout_check_off_warmup, values)
    val number = item.sets.take(setIndex + 1).count { it.type == SetType.working }
    return stringResource(R.string.workout_check_off_set, "$number", values)
}

/** Actions for the current exercise that only affect the running workout. */
@Composable
private fun ExerciseActionsMenu(
    isSkipped: Boolean,
    onOpenDetails: () -> Unit,
    onLinkSuperset: () -> Unit,
    onToggleSkip: () -> Unit,
    onSubstitute: () -> Unit,
    onRemove: () -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.workout_exercise_actions),
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.exercises_details_header)) },
                leadingIcon = { Icon(Icons.Outlined.Info, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onOpenDetails()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_superset_title)) },
                leadingIcon = { Icon(Icons.Filled.Link, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onLinkSuperset()
                },
            )
            HorizontalDivider()
            DropdownMenuItem(
                text = {
                    Text(
                        stringResource(
                            if (isSkipped) R.string.workout_restore_exercise
                            else R.string.workout_skip
                        )
                    )
                },
                leadingIcon = {
                    Icon(
                        if (isSkipped) Icons.AutoMirrored.Filled.Undo else Icons.Filled.SkipNext,
                        contentDescription = null,
                    )
                },
                onClick = {
                    isOpen = false
                    onToggleSkip()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_substitute)) },
                leadingIcon = { Icon(Icons.Filled.SwapHoriz, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onSubstitute()
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.workout_remove_exercise)) },
                leadingIcon = { Icon(Icons.Filled.Delete, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onRemove()
                },
            )
        }
    }
}

/** The arrow shows that a tap opens something. It follows the last word of a long name. */
@Composable
private fun ExerciseTitle(name: String, modifier: Modifier = Modifier) {
    val arrow = "arrow"
    Text(
        text =
            buildAnnotatedString {
                append("$name\u00A0")
                appendInlineContent(arrow)
            },
        inlineContent =
            mapOf(
                arrow to
                    InlineTextContent(
                        Placeholder(1.em, 1.em, PlaceholderVerticalAlign.TextCenter)
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.fillMaxSize().testTag(EXERCISE_TITLE_ARROW_TAG),
                        )
                    }
            ),
        style = MaterialTheme.typography.titleLarge,
        // A screen reader only reads the name.
        modifier = modifier.semantics { text = AnnotatedString(name) },
    )
}

const val EXERCISE_TITLE_ARROW_TAG = "exerciseTitleArrow"

/** The gyms tell machines of the same kind apart. */
@Composable
private fun VariantMenuText(variant: Variant, gyms: List<Gym>?) {
    Column {
        Text(AppFormatting.localizedEquipment(variant.equipment, AppFormatting.isGermanLocale()))
        if (gyms != null) {
            val names = gyms.filter { it.id in variant.gymIds }.joinToString { it.name }
            Text(
                when {
                    variant.gymAvailability == GymAvailability.allGyms ->
                        stringResource(R.string.variants_all_gyms)
                    else -> names.ifEmpty { stringResource(R.string.variants_unassigned) }
                },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
