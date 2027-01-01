package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AttachmentDraft
import at.leonhorner.justanothergymapp.data.LocalMediaStorage

/** Opens the section of the main image, or says how to choose one of the photos. */
@Composable
fun MainImageRow(storage: LocalMediaStorage, attachments: AttachmentDraft, onAdjust: () -> Unit) {
    val mainImage = attachments.mainImage
    if (mainImage != null) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier =
                Modifier.fillMaxWidth()
                    .padding(top = 8.dp)
                    .clip(MaterialTheme.shapes.medium)
                    .clickable(role = Role.Button, onClick = onAdjust)
                    .heightIn(min = 48.dp)
                    .padding(vertical = 4.dp),
        ) {
            MainImageThumbnail(storage, mainImage)
            Column(modifier = Modifier.weight(1f)) {
                Text(stringResource(R.string.main_image_adjust))
                Text(
                    stringResource(R.string.main_image_adjust_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    } else if (attachments.current.any { !LocalMediaStorage.isVideo(it) }) {
        Text(
            stringResource(R.string.main_image_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 8.dp),
        )
    }
}
