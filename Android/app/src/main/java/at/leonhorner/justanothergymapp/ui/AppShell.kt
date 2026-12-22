package at.leonhorner.justanothergymapp.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SportsGymnastics
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseLibraryScreen
import at.leonhorner.justanothergymapp.ui.plans.PlansScreen
import at.leonhorner.justanothergymapp.ui.settings.SettingsScreen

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
) {
    val state by store.state.collectAsState()
    var selectedTab by rememberSaveable { mutableStateOf(AppTab.TRAINING) }
    var openCreatePlan by rememberSaveable { mutableStateOf(false) }
    var openCSVImport by rememberSaveable { mutableStateOf(false) }
    var openBackupImport by rememberSaveable { mutableStateOf(false) }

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
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            when (selectedTab) {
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
                AppTab.TRAINING, AppTab.STATISTICS -> TabPlaceholder(selectedTab)
            }
        }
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
