package at.leonhorner.justanothergymapp.ui.settings

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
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
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GymsManagementSheet(
    store: GymStore,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    var showAddDialog by remember { mutableStateOf(false) }
    var newGymName by remember { mutableStateOf("") }
    var renamingGym by remember { mutableStateOf<Gym?>(null) }
    var renameText by remember { mutableStateOf("") }
    var deletingGym by remember { mutableStateOf<Gym?>(null) }
    var detailGym by remember { mutableStateOf<Gym?>(null) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxSize().dismissesKeyboard(),
            color = MaterialTheme.colorScheme.background,
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(stringResource(R.string.settings_gyms)) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
                            }
                        },
                        actions = {
                            IconButton(onClick = { showAddDialog = true }) {
                                Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.gyms_add))
                            }
                        },
                    )
                },
            ) { innerPadding ->
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    if (state.snapshot.gyms.isEmpty()) {
                        item {
                            GymSectionCard {
                                Text(
                                    text = stringResource(R.string.gyms_empty_hint),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Spacer(Modifier.height(10.dp))
                                Button(onClick = { showAddDialog = true }) {
                                    Text(stringResource(R.string.gyms_add))
                                }
                            }
                        }
                    }

                    items(state.snapshot.gyms, key = { it.id }) { gym ->
                        val assignedCount = state.snapshot.variants.count { it.isAvailable(gym.id) }
                        GymSectionCard(modifier = Modifier.clickable { detailGym = gym }) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = gym.name,
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                                    )
                                    Text(
                                        text = stringResource(R.string.gyms_variant_count, assignedCount),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                IconButton(onClick = {
                                    renamingGym = gym
                                    renameText = gym.name
                                }) {
                                    Icon(Icons.Filled.Edit, contentDescription = stringResource(R.string.common_edit))
                                }
                                IconButton(onClick = { deletingGym = gym }) {
                                    Icon(
                                        Icons.Filled.Delete,
                                        contentDescription = stringResource(R.string.common_delete),
                                        tint = MaterialTheme.colorScheme.error,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddDialog) {
        AlertDialog(
            onDismissRequest = {
                showAddDialog = false
                newGymName = ""
            },
            title = { Text(stringResource(R.string.gyms_add)) },
            text = {
                OutlinedTextField(
                    value = newGymName,
                    onValueChange = { newGymName = it },
                    label = { Text(stringResource(R.string.gyms_name_label)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                Button(
                    enabled = newGymName.trim().isNotEmpty(),
                    onClick = {
                        store.addGym(newGymName.trim())
                        showAddDialog = false
                        newGymName = ""
                    },
                ) {
                    Text(stringResource(R.string.common_add))
                }
            },
            dismissButton = {
                TextButton(onClick = {
                    showAddDialog = false
                    newGymName = ""
                }) { Text(stringResource(R.string.common_cancel)) }
            },
        )
    }

    renamingGym?.let { gym ->
        AlertDialog(
            onDismissRequest = { renamingGym = null },
            title = { Text(stringResource(R.string.gyms_rename)) },
            text = {
                OutlinedTextField(
                    value = renameText,
                    onValueChange = { renameText = it },
                    label = { Text(stringResource(R.string.gyms_name_label)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                Button(
                    enabled = renameText.trim().isNotEmpty(),
                    onClick = {
                        store.renameGym(gym.id, renameText.trim())
                        renamingGym = null
                    },
                ) { Text(stringResource(R.string.common_save)) }
            },
            dismissButton = {
                TextButton(onClick = { renamingGym = null }) { Text(stringResource(R.string.common_cancel)) }
            },
        )
    }

    deletingGym?.let { gym ->
        GymConfirmDialog(
            title = stringResource(R.string.gyms_delete_title, gym.name),
            message = stringResource(R.string.gyms_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteGym(gym.id)
                deletingGym = null
            },
            onDismiss = { deletingGym = null },
        )
    }

    detailGym?.let { gym ->
        val freshGym = state.snapshot.gyms.firstOrNull { it.id == gym.id }
        if (freshGym != null) {
            GymDetailSheet(store = store, gym = freshGym, onDismiss = { detailGym = null })
        } else {
            detailGym = null
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GymDetailSheet(
    store: GymStore,
    gym: Gym,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val exerciseNameById = state.snapshot.exercises.associate { it.id to it.name }
    val available = state.snapshot.variants.filter { it.isAvailable(gym.id) }
    val adoptable = state.snapshot.variants.filter { !it.isAvailable(gym.id) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxSize().dismissesKeyboard(),
            color = MaterialTheme.colorScheme.background,
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(gym.name) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
                            }
                        },
                    )
                },
            ) { innerPadding ->
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    item {
                        GymSectionCard(header = stringResource(R.string.gyms_assigned_variants)) {
                            if (available.isEmpty()) {
                                Text(
                                    text = stringResource(R.string.gyms_no_assigned),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            } else {
                                available.forEach { variant ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(exerciseNameById[variant.exerciseId] ?: "—", fontWeight = FontWeight.Medium)
                                            Text(
                                                text = variant.equipment,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            )
                                        }
                                        if (variant.gymAvailability == GymAvailability.allGyms) {
                                            GymTagPill(text = stringResource(R.string.variants_all_gyms))
                                        } else {
                                            TextButton(onClick = { store.removeVariantFromGym(variant.id, gym.id) }) {
                                                Text(stringResource(R.string.gyms_remove))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (adoptable.isNotEmpty()) {
                        item {
                            GymSectionCard(header = stringResource(R.string.gyms_adoptable_variants)) {
                                adoptable.forEach { variant ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(exerciseNameById[variant.exerciseId] ?: "—", fontWeight = FontWeight.Medium)
                                            Text(
                                                text = variant.equipment,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            )
                                        }
                                        OutlinedButton(onClick = { store.adoptVariant(variant.id, gym.id) }) {
                                            Icon(Icons.Filled.Add, contentDescription = null)
                                            Spacer(Modifier.width(4.dp))
                                            Text(stringResource(R.string.gyms_adopt))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
