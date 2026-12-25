package at.leonhorner.justanothergymapp.ui.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.export.BackupMergePreview
import at.leonhorner.justanothergymapp.data.UnpackedMediaBackup

@Composable
fun BackupImportPreviewSheet(
    preview: BackupMergePreview,
    /** The photos and videos of the backup, or `null` for a backup without them. */
    media: UnpackedMediaBackup?,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.backup_preview_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                PreviewRow(
                    stringResource(R.string.settings_gyms),
                    preview.addedGyms.size,
                    preview.skippedGymCount,
                )
                PreviewRow(
                    stringResource(R.string.tab_exercises),
                    preview.addedExercises.size,
                    preview.skippedExerciseCount,
                )
                PreviewRow(
                    stringResource(R.string.backup_variants),
                    preview.addedVariants.size,
                    preview.skippedVariantCount,
                )
                PreviewRow(
                    stringResource(R.string.tab_plans),
                    preview.addedPlans.size,
                    preview.skippedPlanCount,
                )
                PreviewRow(
                    stringResource(R.string.backup_workouts),
                    preview.addedSessions.size,
                    preview.skippedSessionCount,
                )
                PreviewRow(
                    stringResource(R.string.body_weight_title),
                    preview.addedBodyWeights.size,
                    preview.skippedBodyWeightCount,
                )

                media?.let {
                    PreviewRow(
                        stringResource(R.string.backup_media),
                        it.files.size,
                        it.skippedCount,
                    )
                }

                if (preview.warnings.isNotEmpty()) {
                    Spacer(Modifier.height(6.dp))
                    preview.warnings.forEach { warning ->
                        Text(
                            text = warning,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.error,
                        )
                    }
                }
            }
        },
        confirmButton = {
            val additions = preview.totalAdditions + (media?.files?.size ?: 0)
            Button(onClick = onConfirm, enabled = additions > 0) {
                Text(pluralStringResource(R.plurals.backup_import_confirm, additions, additions))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.common_cancel))
            }
        },
    )
}

@Composable
private fun PreviewRow(label: String, added: Int, skipped: Int) {
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, fontWeight = FontWeight.Medium)
        Text(
            text = stringResource(R.string.backup_row_counts, added, skipped),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
