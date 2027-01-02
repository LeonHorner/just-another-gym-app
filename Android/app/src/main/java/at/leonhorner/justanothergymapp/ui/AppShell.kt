package at.leonhorner.justanothergymapp.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.PlayCircle
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.training.PendingWorkoutStart
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.components.GymFullScreen
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import at.leonhorner.justanothergymapp.ui.components.gymTopBarColors
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseLibraryScreen
import at.leonhorner.justanothergymapp.ui.exercises.LocalIsWorkoutRunning
import at.leonhorner.justanothergymapp.ui.planned.LocalRunningPlannedWorkoutId
import at.leonhorner.justanothergymapp.ui.planned.LocalStartPlannedWorkout
import at.leonhorner.justanothergymapp.ui.plans.PlansScreen
import at.leonhorner.justanothergymapp.ui.plans.PlansScreenState
import at.leonhorner.justanothergymapp.ui.plans.PlansSection
import at.leonhorner.justanothergymapp.ui.plans.PlansTopBarActions
import at.leonhorner.justanothergymapp.ui.settings.SettingsScreen
import at.leonhorner.justanothergymapp.ui.statistics.StatisticsScreen
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import at.leonhorner.justanothergymapp.ui.training.ActiveWorkoutScreen
import at.leonhorner.justanothergymapp.ui.training.HomeScreen
import at.leonhorner.justanothergymapp.ui.training.WorkoutCompleteScreen
import at.leonhorner.justanothergymapp.ui.training.attentionPulse
import at.leonhorner.justanothergymapp.ui.training.vibrateRestFinished
import kotlinx.coroutines.launch

enum class AppTab(
    @StringRes val labelRes: Int,
    val icon: ImageVector,
    /** Shorter text for the navigation bar, where a long title does not fit. */
    @StringRes val tabLabelRes: Int = labelRes,
) {
    TRAINING(R.string.tab_training, Icons.Filled.PlayCircle),
    PLANS(R.string.tab_plans, Icons.AutoMirrored.Filled.ListAlt),
    STATISTICS(R.string.tab_statistics, Icons.AutoMirrored.Filled.ShowChart),
    EXERCISES(R.string.tab_exercises, Icons.Filled.FitnessCenter),
    SETTINGS(R.string.tab_settings, Icons.Filled.Settings, R.string.tab_settings_short),
}

@Composable
fun AppShell(
    store: GymStore,
    preferences: AppPreferences,
    sessionManager: ActiveWorkoutSessionManager,
    health: HealthSync? = null,
) {
    val prefState by preferences.state.collectAsState()
    val loadFailure = store.state.collectAsState().value.loadFailure
    if (loadFailure != null) {
        // Every screen would show an empty app, and nothing can be saved until the data is
        // readable.
        DataRecoveryScreen(store = store, failure = loadFailure)
        return
    }
    val activeWorkout by sessionManager.activeController.collectAsState()
    CompositionLocalProvider(
        LocalTracksBodyWeight provides prefState.tracksBodyWeight,
        LocalIsWorkoutRunning provides (activeWorkout != null),
        LocalRunningPlannedWorkoutId provides activeWorkout?.plannedWorkoutId,
        LocalStartPlannedWorkout provides
            { workout ->
                sessionManager.requestStart(
                    PendingWorkoutStart.Planned(
                        workout,
                        gymId = workout.gymId ?: store.state.value.lastSelectedGymId,
                    )
                )
            },
    ) {
        FullScreenHost { AppContent(store, preferences, sessionManager, health) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppContent(
    store: GymStore,
    preferences: AppPreferences,
    sessionManager: ActiveWorkoutSessionManager,
    health: HealthSync?,
) {
    val state by store.state.collectAsState()
    val prefState by preferences.state.collectAsState()
    val activeController by sessionManager.activeController.collectAsState()
    val isWorkoutScreenOpen by sessionManager.isWorkoutScreenOpen.collectAsState()
    val completedWorkout by sessionManager.completedWorkout.collectAsState()
    val pendingStart by sessionManager.pendingStart.collectAsState()
    val showNotificationRationale by sessionManager.showNotificationRationale.collectAsState()
    val restFinishedCount by sessionManager.restFinishedInAppCount.collectAsState()
    val context = LocalContext.current
    val resources = LocalResources.current

    var signaledRestCount by rememberSaveable { mutableIntStateOf(restFinishedCount) }
    LaunchedEffect(restFinishedCount) {
        if (restFinishedCount > signaledRestCount) vibrateRestFinished(context)
        signaledRestCount = restFinishedCount
    }

    val darkTheme =
        when (prefState.appearance) {
            AppAppearance.SYSTEM -> isSystemInDarkTheme()
            AppAppearance.LIGHT -> false
            AppAppearance.DARK -> true
        }

    var selectedTab by rememberSaveable { mutableStateOf(AppTab.TRAINING) }
    val plansScreenState = remember { PlansScreenState() }
    var openBackupImport by rememberSaveable { mutableStateOf(false) }

    val notificationPermissionLauncher =
        rememberLauncherForActivityResult(contract = ActivityResultContracts.RequestPermission()) {
            _ ->
            sessionManager.syncNotificationNow()
        }

    Scaffold(
        modifier = Modifier.dismissesKeyboard(),
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(selectedTab.labelRes),
                        style = MaterialTheme.typography.headlineMedium,
                        modifier = Modifier.semantics { heading() },
                    )
                },
                actions = {
                    if (selectedTab == AppTab.PLANS) PlansTopBarActions(store, plansScreenState)
                },
                colors = gymTopBarColors(),
            )
        },
        bottomBar = {
            Column(modifier = Modifier.fillMaxWidth()) {
                val controller = activeController
                if (controller != null && !isWorkoutScreenOpen) {
                    ActiveWorkoutMiniBar(
                        controller = controller,
                        sessionManager = sessionManager,
                        store = store,
                        onOpen = { sessionManager.openWorkoutScreen() },
                    )
                }
                NavigationBar(
                    containerColor = MaterialTheme.colorScheme.surfaceContainer,
                    tonalElevation = 0.dp,
                ) {
                    AppTab.entries.forEach { tab ->
                        val label = stringResource(tab.tabLabelRes)
                        NavigationBarItem(
                            selected = tab == selectedTab,
                            onClick = { selectedTab = tab },
                            icon = { Icon(imageVector = tab.icon, contentDescription = null) },
                            colors =
                                NavigationBarItemDefaults.colors(
                                    selectedIconColor = MaterialTheme.colorScheme.primary,
                                    selectedTextColor = MaterialTheme.colorScheme.primary,
                                ),
                            label = {
                                BarFontScale {
                                    Text(
                                        text = label,
                                        // Without letter spacing the longest German label fits on
                                        // narrow phones.
                                        style =
                                            MaterialTheme.typography.labelSmall.copy(
                                                letterSpacing = 0.sp
                                            ),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            },
                        )
                    }
                }
            }
        },
    ) { innerPadding ->
        Box(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            when (selectedTab) {
                AppTab.TRAINING ->
                    HomeScreen(
                        store = store,
                        activeWorkoutTitle =
                            activeController?.state?.collectAsState()?.value?.title,
                        onResumeWorkout = { sessionManager.openWorkoutScreen() },
                        onOpenCreatePlan = {
                            plansScreenState.section = PlansSection.TRAINING_PLAN
                            plansScreenState.isCreating = true
                            selectedTab = AppTab.PLANS
                        },
                        onOpenPlannedWorkouts = {
                            plansScreenState.section = PlansSection.SINGLE_WORKOUTS
                            selectedTab = AppTab.PLANS
                        },
                        onOpenBackupImport = {
                            openBackupImport = true
                            selectedTab = AppTab.SETTINGS
                        },
                        onStartPlanDay = { planVersion, day, gymId ->
                            sessionManager.requestStart(
                                PendingWorkoutStart.PlanDay(
                                    planVersionId = planVersion.id,
                                    day = day,
                                    gymId = gymId,
                                )
                            )
                        },
                        onStartFreeWorkout = { gymId ->
                            sessionManager.requestStart(
                                PendingWorkoutStart.Free(
                                    gymId = gymId,
                                    title = resources.getString(R.string.home_free_short),
                                )
                            )
                        },
                    )
                AppTab.PLANS ->
                    PlansScreen(
                        store = store,
                        screenState = plansScreenState,
                        runningDayId =
                            activeController?.state?.collectAsState()?.value?.trainingDayId,
                    )
                AppTab.EXERCISES -> ExerciseLibraryScreen(store = store)
                AppTab.SETTINGS ->
                    SettingsScreen(
                        store = store,
                        preferences = preferences,
                        health = health,
                        openBackupImportTrigger = openBackupImport,
                        onConsumeBackupImportTrigger = { openBackupImport = false },
                    )
                AppTab.STATISTICS ->
                    StatisticsScreen(
                        store = store,
                        darkTheme = darkTheme,
                    )
            }
        }
    }

    val liveController = activeController
    if (liveController != null && isWorkoutScreenOpen) {
        GymFullScreen(onBack = { sessionManager.minimizeWorkout() }) {
            ActiveWorkoutScreen(
                controller = liveController,
                restTimer = sessionManager.restTimer,
                store = store,
                darkTheme = darkTheme,
                onStartRest = { sessionManager.startManualRest() },
                onMinimize = { sessionManager.minimizeWorkout() },
                onFinish = { sessionManager.finishWorkout() },
                onDiscard = { sessionManager.discardWorkout() },
            )
        }
    }

    completedWorkout?.let { completed ->
        val closeSummary = {
            selectedTab = AppTab.TRAINING
            sessionManager.dismissCompletedWorkout()
        }
        GymFullScreen(onBack = closeSummary) {
            WorkoutCompleteScreen(
                workout = completed,
                store = store,
                health = health,
                darkTheme = darkTheme,
                onDone = closeSummary,
            )
        }
    }

    if (pendingStart != null && liveController != null) {
        val current = liveController.state.collectAsState().value
        AlertDialog(
            onDismissRequest = { sessionManager.dismissPendingStart() },
            title = { Text(stringResource(R.string.workout_replace_title)) },
            text = {
                Text(
                    listOfNotNull(
                            stringResource(R.string.workout_replace_message, current.title),
                            current.loggedSetCount
                                .takeIf { it > 0 }
                                ?.let {
                                    pluralStringResource(R.plurals.workout_discard_message, it, it)
                                },
                        )
                        .joinToString("\n\n")
                )
            },
            confirmButton = {
                Button(onClick = { sessionManager.resumeCurrentWorkout() }) {
                    Text(stringResource(R.string.workout_resume_current))
                }
            },
            dismissButton = {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    TextButton(onClick = { sessionManager.dismissPendingStart() }) {
                        Text(stringResource(R.string.common_cancel))
                    }
                    TextButton(onClick = { sessionManager.replaceWithPendingStart() }) {
                        Text(
                            text = stringResource(R.string.workout_discard_and_start),
                            color = MaterialTheme.colorScheme.error,
                        )
                    }
                }
            },
        )
    }

    if (showNotificationRationale) {
        AlertDialog(
            onDismissRequest = { sessionManager.dismissNotificationRationale() },
            title = { Text(stringResource(R.string.notif_perm_title)) },
            text = { Text(stringResource(R.string.notif_perm_body)) },
            confirmButton = {
                Button(
                    onClick = {
                        sessionManager.dismissNotificationRationale()
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted =
                                ContextCompat.checkSelfPermission(
                                    context,
                                    Manifest.permission.POST_NOTIFICATIONS,
                                ) == PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                notificationPermissionLauncher.launch(
                                    Manifest.permission.POST_NOTIFICATIONS
                                )
                            }
                        }
                    }
                ) {
                    Text(stringResource(R.string.notif_perm_allow))
                }
            },
            dismissButton = {
                TextButton(onClick = { sessionManager.dismissNotificationRationale() }) {
                    Text(stringResource(R.string.notif_perm_not_now))
                }
            },
        )
    }

    state.lastError?.let { msg ->
        AlertDialog(
            onDismissRequest = { store.clearError() },
            title = { Text(stringResource(R.string.common_error_title)) },
            text = { Text(msg) },
            confirmButton = {
                TextButton(onClick = { store.clearError() }) {
                    Text(stringResource(R.string.common_ok))
                }
            },
        )
    }
}

@Composable
private fun ActiveWorkoutMiniBar(
    controller: ActiveWorkoutController,
    sessionManager: ActiveWorkoutSessionManager,
    store: GymStore,
    onOpen: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val timerSnap by sessionManager.restTimer.snapshot.collectAsState()
    val storeState by store.state.collectAsState()

    val gymName =
        workout.gymId?.let { id -> storeState.snapshot.gyms.firstOrNull { it.id == id }?.name }
    val currentExName =
        workout.currentExercise?.let { item ->
            storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }?.name
        }
    val variantLabel = storeState.variantLabel(workout.currentExercise?.variantId)
    val subtitle = listOfNotNull(currentExName, variantLabel, gymName).joinToString(" · ")
    val isRestFinished = timerSnap.state is RestTimerState.Finished

    Surface(
        onClick = onOpen,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        shadowElevation = 6.dp,
        shape = MaterialTheme.shapes.large,
        modifier =
            Modifier.fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 6.dp)
                .attentionPulse(active = isRestFinished),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                imageVector =
                    if (isRestFinished) Icons.Filled.CheckCircle else Icons.Filled.PlayArrow,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(22.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(modifier = Modifier.weight(1f)) {
                // "Rest finished" replaces the title so that it has the full width in every
                // language.
                if (isRestFinished) {
                    Text(
                        text = stringResource(R.string.workout_rest_finished),
                        style =
                            MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                        color = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Assertive },
                    )
                } else {
                    Text(
                        text = workout.title,
                        style =
                            MaterialTheme.typography.titleSmall.copy(
                                fontWeight = FontWeight.SemiBold
                            ),
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (subtitle.isNotBlank()) {
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            Spacer(Modifier.width(8.dp))
            when (timerSnap.state) {
                is RestTimerState.Running -> {
                    Surface(
                        color = GymThemeTokens.SolidGreen,
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                imageVector = Icons.Filled.Timer,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = AppFormatting.formatCountdown(timerSnap.remainingSeconds),
                                style =
                                    MaterialTheme.typography.labelLarge.copy(
                                        fontWeight = FontWeight.Bold
                                    ),
                                color = Color.White,
                            )
                        }
                    }
                }
                is RestTimerState.Finished -> Unit
                is RestTimerState.Idle -> {
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Text(
                            text =
                                "${workout.completedWorkingSetCount}/${workout.totalWorkingSetCount}",
                            style =
                                MaterialTheme.typography.labelLarge.copy(
                                    fontWeight = FontWeight.Bold
                                ),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                        )
                    }
                }
            }
        }
    }
}
