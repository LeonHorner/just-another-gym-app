package at.leonhorner.justanothergymapp.ui.plans

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.Share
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
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.AIPlanChangeKind
import at.leonhorner.justanothergymapp.core.export.AIPlanDiff
import at.leonhorner.justanothergymapp.core.export.AIPlanProposal
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalValidator
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

private enum class AIMode { EXPORT, IMPORT }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AIExchangeSheet(
    store: GymStore,
    plan: Plan,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val context = LocalContext.current
    var mode by remember { mutableStateOf(AIMode.EXPORT) }
    var historyWeeks by remember { mutableIntStateOf(8) }
    var userRequest by remember { mutableStateOf("") }
    var copiedNotice by remember { mutableStateOf(false) }

    var proposalInput by remember { mutableStateOf("") }
    var validatedProposal by remember { mutableStateOf<AIPlanProposal?>(null) }
    var proposalDiff by remember { mutableStateOf<AIPlanDiff?>(null) }
    var validationError by remember { mutableStateOf<String?>(null) }

    val exportText = remember(state.snapshot, plan, historyWeeks, userRequest) {
        AIExporter.buildExportText(
            snapshot = state.snapshot,
            activePlan = plan,
            now = store.now(),
            historyWeeks = historyWeeks,
            userRequest = userRequest.trim().ifEmpty { null },
        )
    }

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
                        title = { Text(stringResource(R.string.ai_exchange_title)) },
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
                        GymSegmentedSelector(
                            options = AIMode.entries,
                            selected = mode,
                            labelFor = {
                                context.getString(
                                    if (it == AIMode.EXPORT) R.string.ai_tab_export else R.string.ai_tab_import,
                                )
                            },
                            onSelect = { mode = it },
                        )
                    }

                    if (mode == AIMode.EXPORT) {
                        item {
                            GymSectionCard(header = stringResource(R.string.ai_history_window)) {
                                GymSegmentedSelector(
                                    options = listOf(6, 7, 8),
                                    selected = historyWeeks,
                                    labelFor = { context.getString(R.string.ai_weeks_label, it) },
                                    onSelect = { historyWeeks = it },
                                )
                                Spacer(Modifier.height(10.dp))
                                OutlinedTextField(
                                    value = userRequest,
                                    onValueChange = { userRequest = it },
                                    label = { Text(stringResource(R.string.ai_request_label)) },
                                    modifier = Modifier.fillMaxWidth(),
                                    minLines = 2,
                                )
                                Spacer(Modifier.height(10.dp))
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(
                                        onClick = {
                                            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                                            cm.setPrimaryClip(ClipData.newPlainText("AI Export", exportText))
                                            copiedNotice = true
                                        },
                                        modifier = Modifier.weight(1f),
                                    ) {
                                        Icon(Icons.Filled.ContentCopy, contentDescription = null)
                                        Spacer(Modifier.width(6.dp))
                                        Text(
                                            stringResource(
                                                if (copiedNotice) R.string.common_copied else R.string.common_copy,
                                            ),
                                        )
                                    }
                                    OutlinedButton(
                                        onClick = {
                                            val intent = Intent(Intent.ACTION_SEND).apply {
                                                type = "text/plain"
                                                putExtra(Intent.EXTRA_TEXT, exportText)
                                            }
                                            context.startActivity(Intent.createChooser(intent, null))
                                        },
                                        modifier = Modifier.weight(1f),
                                    ) {
                                        Icon(Icons.Filled.Share, contentDescription = null)
                                        Spacer(Modifier.width(6.dp))
                                        Text(stringResource(R.string.common_share))
                                    }
                                }
                            }
                        }

                        item {
                            GymSectionCard(header = stringResource(R.string.ai_preview)) {
                                Text(
                                    text = exportText,
                                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    } else {
                        item {
                            GymSectionCard(header = stringResource(R.string.ai_paste_header)) {
                                OutlinedButton(
                                    onClick = {
                                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                                        val clipText = cm.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()
                                        if (!clipText.isNullOrBlank()) {
                                            proposalInput = clipText
                                            validationError = null
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Icon(Icons.Filled.ContentPaste, contentDescription = null)
                                    Spacer(Modifier.width(6.dp))
                                    Text(stringResource(R.string.common_paste_clipboard))
                                }
                                Spacer(Modifier.height(8.dp))
                                OutlinedTextField(
                                    value = proposalInput,
                                    onValueChange = {
                                        proposalInput = it
                                        validatedProposal = null
                                        proposalDiff = null
                                        validationError = null
                                    },
                                    label = { Text(stringResource(R.string.ai_json_label)) },
                                    modifier = Modifier.fillMaxWidth(),
                                    minLines = 6,
                                    textStyle = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                                )
                                Spacer(Modifier.height(10.dp))
                                Button(
                                    enabled = proposalInput.isNotBlank(),
                                    onClick = {
                                        try {
                                            val parsed = AIPlanProposalValidator.parseAndValidate(proposalInput)
                                            validatedProposal = parsed
                                            proposalDiff = AIPlanProposalValidator.diff(
                                                proposal = parsed,
                                                currentVersion = plan.latestVersion,
                                                exercises = state.snapshot.exercises,
                                            )
                                            validationError = null
                                        } catch (e: Exception) {
                                            validatedProposal = null
                                            proposalDiff = null
                                            validationError = e.message ?: "Invalid proposal."
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    Text(stringResource(R.string.ai_validate_button))
                                }

                                validationError?.let { err ->
                                    Spacer(Modifier.height(8.dp))
                                    Text(
                                        text = err,
                                        color = MaterialTheme.colorScheme.error,
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                }
                            }
                        }

                        val diff = proposalDiff
                        val proposal = validatedProposal
                        if (diff != null && proposal != null) {
                            item {
                                GymSectionCard(header = stringResource(R.string.ai_diff_header)) {
                                    Text(
                                        text = diff.summary,
                                        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                                    )
                                    diff.days.forEach { day ->
                                        Spacer(Modifier.height(10.dp))
                                        Text(
                                            text = day.name,
                                            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                                        )
                                        day.changes.forEach { change ->
                                            val (bg, fg) = when (change.kind) {
                                                AIPlanChangeKind.added -> GymThemeTokens.CompletedRowLight to GymThemeTokens.CompletedTextLight
                                                AIPlanChangeKind.modified -> GymThemeTokens.WarningBgLight to GymThemeTokens.WarningTextLight
                                                AIPlanChangeKind.removed -> MaterialTheme.colorScheme.errorContainer to MaterialTheme.colorScheme.onErrorContainer
                                                else -> MaterialTheme.colorScheme.surfaceVariant to MaterialTheme.colorScheme.onSurfaceVariant
                                            }
                                            Column(modifier = Modifier.padding(top = 6.dp)) {
                                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                                    GymTagPill(text = change.kind.rawValue.uppercase(), containerColor = bg, contentColor = fg)
                                                    Text(change.exerciseName, style = MaterialTheme.typography.bodyMedium)
                                                }
                                                if (!change.reason.isNullOrBlank()) {
                                                    Text(
                                                        text = change.reason!!,
                                                        style = MaterialTheme.typography.bodySmall,
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    Spacer(Modifier.height(12.dp))
                                    Button(
                                        onClick = {
                                            val applied = AIPlanProposalValidator.apply(
                                                proposal = proposal,
                                                existingExercises = state.snapshot.exercises,
                                                createdAt = store.now(),
                                            )
                                            applied.newExercises.forEach { store.saveExercise(it) }
                                            store.appendPlanVersion(applied.planVersion, plan.id)
                                            onDismiss()
                                        },
                                        modifier = Modifier.fillMaxWidth(),
                                    ) {
                                        Text(stringResource(R.string.ai_apply_button))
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
