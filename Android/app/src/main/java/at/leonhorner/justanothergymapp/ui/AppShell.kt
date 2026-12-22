package at.leonhorner.justanothergymapp.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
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
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SportsGymnastics
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.training.PendingWorkoutStart
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseLibraryScreen
import at.leonhorner.justanothergymapp.ui.plans.PlansScreen
import at.leonhorner.justanothergymapp.ui.settings.SettingsScreen
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import at.leonhorner.justanothergymapp.ui.training.ActiveWorkoutScreen
import at.leonhorner.justanothergymapp.ui.training.HomeScreen

enum class AppTab(
    @StringRes val labelRes: Int,
    val icon: ImageVector,
) {
    TRAINING(R.string.tab_training, Icons.Filled.SportsGymnastics),
    PLANS(R.string.tab_plans, Icons.AutoMirrored.Filled.ListAlt),
    STATISTICS(R.string.tab_statistics, Icons.AutoMirrored.Filled.ShowChart),
    EXERCISES(R.string.tab_exercises, Icons.Filled.FitnessCenter),
    SETTINGS(R.string.tab_settings, Icons.Filled.Settings),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppShell(
    store: GymStore,
    preferences: AppPreferences,
    sessionManager: ActiveWorkoutSessionManager,
) {
    val state by store.state.collectAsState()
    val prefState by preferences.state.collectAsState()
    val activeController by sessionManager.activeController.collectAsState()
    val isWorkoutScreenOpen by sessionManager.isWorkoutScreenOpen.collectAsState()
    val pendingStart by sessionManager.pendingStart.collectAsState()
    val showNotificationRationale by sessionManager.showNotificationRationale.collectAsState()
    val context = LocalContext.current

    val darkTheme = when (prefState.appearance) {
        AppAppearance.SYSTEM -> isSystemInDarkTheme()
        AppAppearance.LIGHT -> false
        AppAppearance.DARK -> true
    }

    var selectedTab by rememberSaveable { mutableStateOf(AppTab.TRAINING) }
    var openCreatePlan by rememberSaveable { mutableStateOf(false) }
    var openCSVImport by rememberSaveable { mutableStateOf(false) }
    var openBackupImport by rememberSaveable { mutableStateOf(false) }

    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { _ ->
        sessionManager.syncNotificationNow()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(text = stringResource(selectedTab.labelRes)) },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background,
                    titleContentColor = MaterialTheme.colorScheme.onBackground,
                ),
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
                        darkTheme = darkTheme,
                        onOpen = { sessionManager.openWorkoutScreen() },
                    )
                }
                NavigationBar(
                    containerColor = MaterialTheme.colorScheme.surfaceContainer,
                    tonalElevation = 3.dp,
                ) {
                    AppTab.entries.forEach { tab ->
                        val label = stringResource(tab.labelRes)
                        NavigationBarItem(
                            selected = tab == selectedTab,
                            onClick = { selectedTab = tab },
                            icon = { Icon(imageVector = tab.icon, contentDescription = label) },
                            label = {
                                Text(
                                    text = label,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            },
                        )
                    }
                }
            }
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            when (selectedTab) {
                AppTab.TRAINING -> HomeScreen(
                    store = store,
                    onOpenCreatePlan = {
                        openCreatePlan = true
                        selectedTab = AppTab.PLANS
                    },
                    onOpenCSVImport = {
                        openCSVImport = true
                        selectedTab = AppTab.SETTINGS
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
                            ),
                        )
                    },
                    onStartFreeWorkout = { gymId ->
                        sessionManager.requestStart(
                            PendingWorkoutStart.Free(
                                gymId = gymId,
                                title = context.getString(R.string.home_free_short),
                            ),
                        )
                    },
                )
                AppTab.PLANS -> PlansScreen(
                    store = store,
                    openCreatePlanTrigger = openCreatePlan,
                    onConsumeCreatePlanTrigger = { openCreatePlan = false },
                )
                AppTab.EXERCISES -> ExerciseLibraryScreen(store = store)
                AppTab.SETTINGS -> SettingsScreen(
                    store = store,
                    preferences = preferences,
                    openCSVImportTrigger = openCSVImport,
                    onConsumeCSVImportTrigger = { openCSVImport = false },
                    openBackupImportTrigger = openBackupImport,
                    onConsumeBackupImportTrigger = { openBackupImport = false },
                )
                AppTab.STATISTICS -> TabPlaceholder(selectedTab)
            }
        }
    }

    val liveController = activeController
    if (liveController != null && isWorkoutScreenOpen) {
        Dialog(
            onDismissRequest = { sessionManager.minimizeWorkout() },
            properties = DialogProperties(
                usePlatformDefaultWidth = false,
                decorFitsSystemWindows = false,
            ),
        ) {
            ActiveWorkoutScreen(
                controller = liveController,
                restTimer = sessionManager.restTimer,
                store = store,
                darkTheme = darkTheme,
                onMinimize = { sessionManager.minimizeWorkout() },
                onFinish = { sessionManager.finishWorkout() },
                onDiscard = { sessionManager.discardWorkout() },
            )
        }
    }

    if (pendingStart != null && liveController != null) {
        val currentTitle = liveController.state.collectAsState().value.title
        AlertDialog(
            onDismissRequest = { sessionManager.dismissPendingStart() },
            title = { Text(stringResource(R.string.workout_replace_title)) },
            text = { Text(stringResource(R.string.workout_replace_message, currentTitle)) },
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
                            text = stringResource(R.string.workout_start_new),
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
                            val granted = ContextCompat.checkSelfPermission(
                                context,
                                Manifest.permission.POST_NOTIFICATIONS,
                            ) == PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                            }
                        }
                    },
                ) {
                    Text(stringResource(R.string.notif_perm_allow))
                }
            },
            dismissButton = {
                TextButton(onClick = { sessionManager.dismissNotificationRationale() }) {
                    Text(stringResource(R.string.common_cancel))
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
    darkTheme: Boolean,
    onOpen: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val timerSnap by sessionManager.restTimer.snapshot.collectAsState()
    val storeState by store.state.collectAsState()

    val gymName = workout.gymId?.let { id -> storeState.snapshot.gyms.firstOrNull { it.id == id }?.name }
    val currentExName = workout.currentExercise?.let { item ->
        storeState.snapshot.exercises.firstOrNull { it.id == item.exerciseId }?.name
    }
    val subtitle = listOfNotNull(gymName, currentExName).joinToString(" · ")
    val completedFg = if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight

    Surface(
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        tonalElevation = 6.dp,
        shadowElevation = 4.dp,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clickable(onClick = onOpen),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                imageVector = Icons.Filled.PlayArrow,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(22.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = workout.title,
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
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
                        color = MaterialTheme.colorScheme.primaryContainer,
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                imageVector = Icons.Filled.Timer,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = AppFormatting.formatCountdown(timerSnap.remainingSeconds),
                                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                                color = MaterialTheme.colorScheme.onPrimaryContainer,
                            )
                        }
                    }
                }
                is RestTimerState.Finished -> {
                    Surface(
                        color = if (darkTheme) GymThemeTokens.CompletedRowDark else GymThemeTokens.CompletedRowLight,
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                imageVector = Icons.Filled.CheckCircle,
                                contentDescription = null,
                                tint = completedFg,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = stringResource(R.string.workout_rest_finished),
                                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold),
                                color = completedFg,
                            )
                        }
                    }
                }
                is RestTimerState.Idle -> {
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Text(
                            text = "${workout.completedWorkingSetCount}/${workout.totalWorkingSetCount}",
                            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun TabPlaceholder(tab: AppTab) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(
            imageVector = tab.icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
        )
        Text(
            text = stringResource(tab.labelRes),
            style = MaterialTheme.typography.headlineSmall,
            modifier = Modifier.padding(top = 12.dp),
        )
        Text(
            text = stringResource(R.string.shell_subtitle),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}
