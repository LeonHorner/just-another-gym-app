package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.FormatListBulleted
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.VariantResolver
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.RestTimerController
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Duration
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
fun ActiveWorkoutScreen(
    controller: ActiveWorkoutController,
    restTimer: RestTimerController,
    store: GymStore,
    darkTheme: Boolean = isSystemInDarkTheme(),
    onMinimize: () -> Unit,
    onFinish: () -> Unit,
    onDiscard: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val timerSnap by restTimer.snapshot.collectAsState()
    val storeState by store.state.collectAsState()
    val isGerman = AppFormatting.isGermanLocale()
    val scope = rememberCoroutineScope()

    var elapsedSeconds by remember {
        mutableIntStateOf(Duration.between(workout.startedAt, controller.now()).seconds.toInt().coerceAtLeast(0))
    }
    LaunchedEffect(workout.startedAt) {
        while (true) {
            elapsedSeconds = Duration.between(workout.startedAt, controller.now()).seconds.toInt().coerceAtLeast(0)
            delay(1000L)
        }
    }

    var showOverviewSheet by remember { mutableStateOf(false) }
    var showAddExerciseSheet by remember { mutableStateOf(false) }
    var showFinishSheet by remember { mutableStateOf(false) }
    var supersetIndex by remember { mutableStateOf<Int?>(null) }
    var detailExerciseIndex by remember { mutableStateOf<Int?>(null) }
    var editingSetTarget by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var noteEditingIndex by remember { mutableStateOf<Int?>(null) }
    var noteDraft by remember { mutableStateOf("") }
    var createVariantForExercise by remember { mutableStateOf<Pair<Int, UUID>?>(null) }
    var pillMenuIndex by remember { mutableStateOf<Int?>(null) }

    val pageCount = workout.exercises.size.coerceAtLeast(1)
    val pagerState = rememberPagerState(
        initialPage = workout.selectedExerciseIndex.coerceIn(0, pageCount - 1),
        pageCount = { workout.exercises.size },
    )

    // Keep HorizontalPager and controller.selectedExerciseIndex bi-directionally synchronized.
    LaunchedEffect(workout.selectedExerciseIndex, workout.exercises.size) {
        if (workout.exercises.isNotEmpty()) {
            val target = workout.selectedExerciseIndex.coerceIn(0, workout.exercises.lastIndex)
            if (pagerState.currentPage != target) {
                pagerState.animateScrollToPage(target)
            }
        }
    }
    LaunchedEffect(pagerState.currentPage) {
        if (workout.exercises.isNotEmpty() && pagerState.currentPage != workout.selectedExerciseIndex) {
            controller.selectExercise(pagerState.currentPage)
        }
    }

    val completedBg = if (darkTheme) GymThemeTokens.CompletedRowDark else GymThemeTokens.CompletedRowLight
    val completedFg = if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight
    val warningBg = if (darkTheme) GymThemeTokens.WarningBgDark else GymThemeTokens.WarningBgLight
    val warningFg = if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(workout.title, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            text = AppFormatting.formatCountdown(elapsedSeconds),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                },
                navigationIcon = {
                    IconButton(onClick = onMinimize) {
                        Icon(Icons.Filled.KeyboardArrowDown, contentDescription = stringResource(R.string.workout_minimize))
                    }
                },
                actions = {
                    IconButton(onClick = { showOverviewSheet = true }) {
                        Icon(Icons.AutoMirrored.Filled.FormatListBulleted, contentDescription = stringResource(R.string.workout_overview_title))
                    }
                    TextButton(onClick = { showFinishSheet = true }) {
                        Text(stringResource(R.string.workout_finish_button), fontWeight = FontWeight.SemiBold)
                    }
                },
            )
        },
        bottomBar = {
            Column(modifier = Modifier.fillMaxWidth()) {
                workout.undoDeletedSet?.let {
                    Surface(
                        color = MaterialTheme.colorScheme.inverseSurface,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 6.dp),
                        shape = RoundedCornerShape(12.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = stringResource(R.string.workout_set_deleted),
                                color = MaterialTheme.colorScheme.inverseOnSurface,
                                modifier = Modifier.weight(1f),
                            )
                            TextButton(onClick = { controller.restoreDeletedSet(store) }) {
                                Text(stringResource(R.string.workout_undo), color = GymThemeTokens.AlphaBlueDark)
                            }
                            IconButton(onClick = { controller.dismissUndo() }) {
                                Icon(Icons.Filled.Close, contentDescription = null, tint = MaterialTheme.colorScheme.inverseOnSurface)
                            }
                        }
                    }
                }

                when (val ts = timerSnap.state) {
                    is RestTimerState.Idle -> Unit
                    is RestTimerState.Running -> {
                        Surface(
                            color = MaterialTheme.colorScheme.primaryContainer,
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            shape = RoundedCornerShape(16.dp),
                            tonalElevation = 4.dp,
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Filled.Timer, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                                Text(
                                    text = AppFormatting.formatCountdown(timerSnap.remainingSeconds),
                                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                                    color = MaterialTheme.colorScheme.onPrimaryContainer,
                                )
                                Spacer(Modifier.weight(1f))
                                TextButton(onClick = { restTimer.adjust(-15) }) { Text("−15s") }
                                TextButton(onClick = { restTimer.adjust(15) }) { Text("+15s") }
                                TextButton(onClick = { restTimer.adjust(30) }) { Text("+30s") }
                                TextButton(onClick = { restTimer.cancelAndDismiss() }) { Text(stringResource(R.string.workout_skip)) }
                            }
                        }
                    }
                    is RestTimerState.Finished -> {
                        Surface(
                            color = completedBg,
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            shape = RoundedCornerShape(16.dp),
                            tonalElevation = 4.dp,
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = completedFg)
                                Text(
                                    text = stringResource(R.string.workout_rest_finished),
                                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                                    color = completedFg,
                                )
                                Spacer(Modifier.weight(1f))
                                TextButton(onClick = { restTimer.adjust(15) }) { Text("+15s") }
                                TextButton(onClick = { restTimer.adjust(30) }) { Text("+30s") }
                                TextButton(onClick = { restTimer.cancelAndDismiss() }) { Text(stringResource(R.string.workout_dismiss)) }
                            }
                        }
                    }
                }
            }
        },
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            if (workout.exercises.isNotEmpty()) {
                // Horizontal pill strip with tap-to-jump and long-press reorder/superset menu
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    workout.exercises.forEachIndexed { idx, item ->
                        val isSelected = idx == workout.selectedExerciseIndex
                        val workingSets = item.sets.filter { it.type == SetType.working }
                        val allDone = workingSets.isNotEmpty() && workingSets.all { it.isCompleted }
                        val bg = when {
                            isSelected -> MaterialTheme.colorScheme.primary
                            allDone -> completedBg
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        val fg = when {
                            isSelected -> MaterialTheme.colorScheme.onPrimary
                            allDone -> completedFg
                            else -> MaterialTheme.colorScheme.onSurfaceVariant
                        }
                        Box {
                            Surface(
                                shape = RoundedCornerShape(999.dp),
                                color = bg,
                                modifier = Modifier
                                    .alpha(if (item.isSkipped) 0.45f else 1f)
                                    .clip(RoundedCornerShape(999.dp))
                                    .combinedClickable(
                                        onClick = {
                                            controller.selectExercise(idx)
                                            scope.launch { pagerState.animateScrollToPage(idx) }
                                        },
                                        onLongClick = { pillMenuIndex = idx },
                                    ),
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    Text(
                                        text = controller.pillLabel(idx),
                                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                                        color = fg,
                                    )
                                    if (allDone && !isSelected) {
                                        Icon(Icons.Filled.Check, contentDescription = null, tint = fg, modifier = Modifier.size(14.dp))
                                    }
                                }
                            }
                            DropdownMenu(expanded = pillMenuIndex == idx, onDismissRequest = { pillMenuIndex = null }) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.workout_move_earlier)) },
                                    leadingIcon = { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = null) },
                                    enabled = idx > 0,
                                    onClick = {
                                        pillMenuIndex = null
                                        controller.moveExercise(idx, idx - 1)
                                    },
                                )
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.workout_move_later)) },
                                    leadingIcon = { Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null) },
                                    enabled = idx < workout.exercises.lastIndex,
                                    onClick = {
                                        pillMenuIndex = null
                                        controller.moveExercise(idx, idx + 1)
                                    },
                                )
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.workout_superset_title)) },
                                    leadingIcon = { Icon(Icons.Filled.Link, contentDescription = null) },
                                    onClick = {
                                        pillMenuIndex = null
                                        supersetIndex = idx
                                    },
                                )
                            }
                        }
                    }
                }

                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.weight(1f),
                ) { pageIdx ->
                    val item = workout.exercises.getOrNull(pageIdx) ?: return@HorizontalPager
                    val exercise = storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }
                    val variant = item.variantId?.let { vid -> storeState.snapshot.variants.firstOrNull { it.id == vid } }
                    val matchingVariants = VariantResolver.matchingVariants(item.exerciseId, workout.gymId, storeState.snapshot.variants)
                    val adoptableVariants = workout.gymId?.let { gymId ->
                        VariantResolver.adoptableVariants(item.exerciseId, gymId, storeState.snapshot.variants)
                    }.orEmpty()
                    val gymName = workout.gymId?.let { gid -> storeState.snapshot.gyms.firstOrNull { it.id == gid }?.name }
                    var showVariantMenu by remember { mutableStateOf(false) }

                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item {
                            GymSectionCard {
                                Text(
                                    text = exercise?.name ?: "—",
                                    style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.Bold),
                                    modifier = Modifier.clickable { detailExerciseIndex = pageIdx },
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    text = stringResource(
                                        R.string.workout_target_range,
                                        AppFormatting.formatRepRange(item.repRange),
                                    ),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )

                                Spacer(Modifier.height(8.dp))
                                Box {
                                    OutlinedButton(onClick = { showVariantMenu = true }) {
                                        Text(
                                            variant?.equipment?.let { AppFormatting.localizedEquipment(it, isGerman) }
                                                ?: stringResource(R.string.workout_choose_variant),
                                        )
                                    }
                                    DropdownMenu(expanded = showVariantMenu, onDismissRequest = { showVariantMenu = false }) {
                                        matchingVariants.forEach { v ->
                                            DropdownMenuItem(
                                                text = { Text(AppFormatting.localizedEquipment(v.equipment, isGerman)) },
                                                onClick = {
                                                    showVariantMenu = false
                                                    controller.selectVariant(pageIdx, v.id, store)
                                                },
                                            )
                                        }
                                        adoptableVariants.forEach { v ->
                                            DropdownMenuItem(
                                                text = {
                                                    Text(
                                                        stringResource(
                                                            R.string.workout_adopt_variant,
                                                            AppFormatting.localizedEquipment(v.equipment, isGerman),
                                                        ),
                                                    )
                                                },
                                                onClick = {
                                                    showVariantMenu = false
                                                    controller.adoptVariantForSessionGym(pageIdx, v.id, store)
                                                },
                                            )
                                        }
                                        DropdownMenuItem(
                                            text = {
                                                Text(
                                                    if (gymName != null) stringResource(R.string.workout_create_variant_gym, gymName)
                                                    else stringResource(R.string.variants_add),
                                                )
                                            },
                                            leadingIcon = { Icon(Icons.Filled.Add, contentDescription = null) },
                                            onClick = {
                                                showVariantMenu = false
                                                createVariantForExercise = pageIdx to item.exerciseId
                                            },
                                        )
                                    }
                                }

                                if (variant != null && variant.settings.isNotBlank()) {
                                    Spacer(Modifier.height(8.dp))
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(
                                            Icons.Filled.Tune,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                            modifier = Modifier.size(16.dp),
                                        )
                                        Spacer(Modifier.width(6.dp))
                                        Text(
                                            text = variant.settings,
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    }
                                }

                                val nextWeight = item.sets.firstOrNull { it.type == SetType.working && !it.isCompleted }
                                    ?.let { it.weight ?: it.suggestedWeight }
                                variant?.machineLoadBreakdown(nextWeight)?.let { breakdown ->
                                    Spacer(Modifier.height(6.dp))
                                    GymTagPill(text = AppFormatting.formatMachineLoadCue(breakdown, storeState.weightUnit, isGerman))
                                }

                                Spacer(Modifier.height(8.dp))
                                Text(
                                    text = AppFormatting.rationaleText(item.rationale, isGerman),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )

                                if (item.isStagnating && item.resetWeight != null) {
                                    Spacer(Modifier.height(8.dp))
                                    Surface(color = warningBg, shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth()) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text(
                                                text = stringResource(
                                                    R.string.workout_stagnation_reset,
                                                    AppFormatting.formatWeight(item.resetWeight, variant?.weightKind ?: WeightKind.absolute, storeState.weightUnit),
                                                ),
                                                color = warningFg,
                                                style = MaterialTheme.typography.bodySmall,
                                                modifier = Modifier.weight(1f),
                                            )
                                            TextButton(onClick = { controller.applyManualStagnationReset(pageIdx) }) {
                                                Text(stringResource(R.string.workout_apply_reset), color = warningFg, fontWeight = FontWeight.Bold)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Tabular set list
                        item {
                            GymSectionCard {
                                Row(modifier = Modifier.fillMaxWidth().padding(bottom = 6.dp)) {
                                    Text("#", style = MaterialTheme.typography.labelSmall, modifier = Modifier.width(28.dp))
                                    Text(stringResource(R.string.workout_prev), style = MaterialTheme.typography.labelSmall, modifier = Modifier.weight(1.1f))
                                    Text(storeState.weightUnit.rawValue, style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
                                    Text(stringResource(R.string.workout_reps), style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, modifier = Modifier.weight(0.8f))
                                    if (storeState.showRIRColumn) {
                                        Text("RIR", style = MaterialTheme.typography.labelSmall, textAlign = TextAlign.Center, modifier = Modifier.weight(0.6f))
                                    }
                                    Spacer(Modifier.width(68.dp))
                                }

                                var workingCounter = 0
                                item.sets.forEachIndexed { setIdx, row ->
                                    val label = if (row.type == SetType.warmUp) "W" else {
                                        workingCounter += 1
                                        "$workingCounter"
                                    }
                                    val prevText = if (row.type == SetType.working) {
                                        item.previousSets.getOrNull(workingCounter - 1)?.let {
                                            AppFormatting.formatSetCompact(it, variant?.weightKind ?: WeightKind.absolute)
                                        } ?: "—"
                                    } else {
                                        "—"
                                    }
                                    val canCheck = controller.isSetCheckOffEnabled(pageIdx, setIdx)
                                    val rowBg = if (row.isCompleted) completedBg else MaterialTheme.colorScheme.surface
                                    val rowFg = if (row.isCompleted) completedFg else MaterialTheme.colorScheme.onSurface

                                    Surface(
                                        color = rowBg,
                                        shape = RoundedCornerShape(10.dp),
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(vertical = 3.dp)
                                            .alpha(if (canCheck || row.isCompleted) 1f else 0.55f),
                                    ) {
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 6.dp, vertical = 6.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text(
                                                text = label,
                                                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                                                color = if (row.type == SetType.warmUp) MaterialTheme.colorScheme.primary else rowFg,
                                                modifier = Modifier.width(24.dp),
                                            )
                                            Text(
                                                text = prevText,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                maxLines = 1,
                                                modifier = Modifier.weight(1.1f),
                                            )
                                            Text(
                                                text = AppFormatting.formatSignedWeightCell(
                                                    row.weight ?: row.suggestedWeight,
                                                    variant?.weightKind ?: WeightKind.absolute,
                                                ),
                                                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                                                color = rowFg,
                                                textAlign = TextAlign.Center,
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .clickable { editingSetTarget = pageIdx to setIdx }
                                                    .padding(vertical = 6.dp),
                                            )
                                            Text(
                                                text = (row.reps ?: row.suggestedReps)?.toString() ?: "—",
                                                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                                                color = rowFg,
                                                textAlign = TextAlign.Center,
                                                modifier = Modifier
                                                    .weight(0.8f)
                                                    .clickable { editingSetTarget = pageIdx to setIdx }
                                                    .padding(vertical = 6.dp),
                                            )
                                            if (storeState.showRIRColumn) {
                                                Text(
                                                    text = row.rir?.toString() ?: "—",
                                                    style = MaterialTheme.typography.bodyMedium,
                                                    color = rowFg,
                                                    textAlign = TextAlign.Center,
                                                    modifier = Modifier
                                                        .weight(0.6f)
                                                        .clickable { editingSetTarget = pageIdx to setIdx }
                                                        .padding(vertical = 6.dp),
                                                )
                                            }
                                            IconButton(
                                                enabled = canCheck,
                                                onClick = { controller.toggleCheckOff(pageIdx, setIdx, store) },
                                                modifier = Modifier.size(36.dp),
                                            ) {
                                                Icon(
                                                    imageVector = if (row.isCompleted) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                                                    contentDescription = stringResource(R.string.notif_check_off),
                                                    tint = when {
                                                        row.isCompleted -> completedFg
                                                        canCheck -> MaterialTheme.colorScheme.primary
                                                        else -> MaterialTheme.colorScheme.outline
                                                    },
                                                )
                                            }
                                            IconButton(
                                                onClick = { controller.deleteSet(pageIdx, setIdx, store) },
                                                modifier = Modifier.size(32.dp),
                                            ) {
                                                Icon(
                                                    Icons.Filled.Delete,
                                                    contentDescription = stringResource(R.string.common_delete),
                                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    modifier = Modifier.size(18.dp),
                                                )
                                            }
                                        }
                                    }
                                }

                                Spacer(Modifier.height(10.dp))
                                FlowRow(
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    OutlinedButton(onClick = { controller.addWarmUpSet(pageIdx, store) }) {
                                        Text("+ ${stringResource(R.string.workout_warmup)}")
                                    }
                                    OutlinedButton(onClick = { controller.addWorkingSet(pageIdx) }) {
                                        Text("+ ${stringResource(R.string.workout_add_set)}")
                                    }
                                    TextButton(onClick = { supersetIndex = pageIdx }) {
                                        Icon(Icons.Filled.Link, contentDescription = null)
                                        Spacer(Modifier.width(4.dp))
                                        Text(stringResource(R.string.plans_superset_group))
                                    }
                                    TextButton(onClick = {
                                        noteDraft = item.note
                                        noteEditingIndex = pageIdx
                                    }) {
                                        Text(stringResource(R.string.workout_note_button))
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                // Free workout with no exercises yet
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(24.dp),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(stringResource(R.string.workout_free_empty), style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.height(12.dp))
                    Button(onClick = { showAddExerciseSheet = true }) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.plans_add_exercise))
                    }
                }
            }
        }
    }

    editingSetTarget?.let { (exIdx, setIdx) ->
        val item = workout.exercises.getOrNull(exIdx)
        val row = item?.sets?.getOrNull(setIdx)
        if (item != null && row != null) {
            val variant = item.variantId?.let { vid -> storeState.snapshot.variants.firstOrNull { it.id == vid } }
            val isNextUnlogged = !row.isCompleted && controller.nextUnloggedSetIndex(exIdx) == setIdx
            SetInputBottomSheet(
                row = row,
                variant = variant,
                weightUnit = storeState.weightUnit,
                showRIR = storeState.showRIRColumn,
                isNextUnlogged = isNextUnlogged,
                onSave = { w, r, rir, checkOff ->
                    controller.updateSet(exIdx, setIdx, w, r, rir, confirmCheckOff = checkOff, store = store)
                },
                onDismiss = { editingSetTarget = null },
            )
        }
    }

    detailExerciseIndex?.let { idx ->
        val item = workout.exercises.getOrNull(idx)
        val ex = item?.let { itItem -> storeState.snapshot.exercises.firstOrNull { it.id == itItem.exerciseId } }
        val variant = item?.variantId?.let { vid -> storeState.snapshot.variants.firstOrNull { it.id == vid } }
        if (item != null && ex != null) {
            ActiveExerciseDetailSheet(ex, variant, item, store, onDismiss = { detailExerciseIndex = null })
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
            onDismiss = { showOverviewSheet = false },
        )
    }

    if (showAddExerciseSheet) {
        AddExerciseSheet(
            store = store,
            onPick = { ex ->
                controller.addExerciseToSession(ex.id, store)
                showAddExerciseSheet = false
            },
            onDismiss = { showAddExerciseSheet = false },
        )
    }

    supersetIndex?.let { idx ->
        LinkSupersetSheet(controller, idx, store, onDismiss = { supersetIndex = null })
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
                Button(onClick = {
                    controller.updateNote(idx, noteDraft)
                    noteEditingIndex = null
                }) { Text(stringResource(R.string.common_save)) }
            },
            dismissButton = {
                TextButton(onClick = { noteEditingIndex = null }) { Text(stringResource(R.string.common_cancel)) }
            },
        )
    }

    createVariantForExercise?.let { (exIdx, exId) ->
        VariantEditorSheet(
            store = store,
            exerciseId = exId,
            existingVariant = null,
            defaultGymId = workout.gymId,
            onSaved = { saved -> controller.selectVariant(exIdx, saved.id, store) },
            onDismiss = { createVariantForExercise = null },
        )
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
