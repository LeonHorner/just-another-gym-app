package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BrokenImage
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.StarBorder
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MediaPreview
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.Duration
import java.util.Locale

private val ThumbnailSize = 96.dp

/** Whether a file was read already, and what it looks like. */
internal data class LoadedMedia(val isLoading: Boolean, val preview: MediaPreview? = null)

@Composable
internal fun rememberMediaPreview(
    storage: LocalMediaStorage,
    filename: String,
    maximumSize: Int,
): LoadedMedia {
    val loaded by
        produceState(LoadedMedia(isLoading = true), filename, maximumSize) {
            val preview = storage.fileFor(filename)?.let { MediaPreview.load(it, maximumSize) }
            value = LoadedMedia(isLoading = false, preview = preview)
        }
    return loaded
}

/** Names the kind of the file and its place among [count] files. */
@Composable
internal fun mediaLabel(filename: String, number: Int, count: Int): String =
    stringResource(
        if (LocalMediaStorage.isVideo(filename)) R.string.media_video_label
        else R.string.media_photo_label,
        number,
        count,
    )

/** "0:12" for a video of twelve seconds. */
internal fun formatVideoTime(duration: Duration): String =
    String.format(Locale.ROOT, "%d:%02d", duration.toMinutes(), duration.seconds % 60)

/** The photos and videos of a variant as a row of previews. A tap opens them in full size. */
@Composable
fun VariantMediaStrip(
    storage: LocalMediaStorage,
    filenames: List<String>,
    modifier: Modifier = Modifier,
    /** Shows a delete button on every preview. */
    onDelete: ((String) -> Unit)? = null,
    /** Marks the main image, if [onToggleMainImage] is set. */
    mainImage: String? = null,
    /** Shows a button on every photo that makes it the main image or takes that back. */
    onToggleMainImage: ((String) -> Unit)? = null,
) {
    var opened by remember { mutableStateOf<String?>(null) }
    Row(
        modifier = modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        filenames.forEachIndexed { index, filename ->
            key(filename) {
                val label = mediaLabel(filename, index + 1, filenames.size)
                Box {
                    MediaThumbnail(storage, filename, label, onClick = { opened = filename })
                    if (onDelete != null) {
                        Box(
                            contentAlignment = Alignment.TopEnd,
                            modifier =
                                Modifier.align(Alignment.TopEnd)
                                    .size(48.dp)
                                    .clickable(role = Role.Button) { onDelete(filename) }
                                    .padding(4.dp),
                        ) {
                            Icon(
                                Icons.Filled.Close,
                                contentDescription = stringResource(R.string.media_delete, label),
                                tint = MaterialTheme.colorScheme.onError,
                                modifier =
                                    Modifier.size(24.dp)
                                        .background(MaterialTheme.colorScheme.error, CircleShape)
                                        .padding(3.dp),
                            )
                        }
                    }
                    if (onToggleMainImage != null && !LocalMediaStorage.isVideo(filename)) {
                        MainImageStar(
                            label = label,
                            isMainImage = filename == mainImage,
                            onClick = { onToggleMainImage(filename) },
                            modifier = Modifier.align(Alignment.BottomStart),
                        )
                    }
                }
            }
        }
    }
    opened?.let { filename ->
        VariantMediaViewer(storage, filenames, filename, onDismiss = { opened = null })
    }
}

@Composable
private fun MainImageStar(
    label: String,
    isMainImage: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        contentAlignment = Alignment.BottomStart,
        modifier =
            modifier
                .size(48.dp)
                .toggleable(isMainImage, role = Role.Checkbox, onValueChange = { onClick() })
                .padding(5.dp),
    ) {
        Icon(
            if (isMainImage) Icons.Filled.Star else Icons.Filled.StarBorder,
            contentDescription = stringResource(R.string.main_image_choose, label),
            tint = Color.White,
            modifier =
                Modifier.size(28.dp)
                    .background(
                        // The white star needs the darker blue in the dark appearance as well.
                        if (isMainImage) GymThemeTokens.AlphaBlueLight
                        else Color.Black.copy(alpha = 0.65f),
                        CircleShape,
                    )
                    .padding(4.dp),
        )
    }
}

@Composable
private fun MediaThumbnail(
    storage: LocalMediaStorage,
    filename: String,
    label: String,
    onClick: () -> Unit,
) {
    val isVideo = LocalMediaStorage.isVideo(filename)
    // Twice the side, because the shorter side of a wide picture has to fill the preview.
    val maximumSize = with(LocalDensity.current) { (ThumbnailSize * 2).roundToPx() }
    val loaded = rememberMediaPreview(storage, filename, maximumSize)
    val duration = loaded.preview?.duration?.let(::formatVideoTime)
    Box(
        contentAlignment = Alignment.Center,
        modifier =
            Modifier.size(ThumbnailSize)
                .clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .clickable(role = Role.Button, onClick = onClick)
                .semantics {
                    contentDescription = listOfNotNull(label, duration).joinToString(", ")
                },
    ) {
        val preview = loaded.preview
        if (preview != null) {
            Image(
                bitmap = remember(preview) { preview.image.asImageBitmap() },
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            if (isVideo) PlayBadge(size = 38)
        } else if (!loaded.isLoading) {
            Icon(
                Icons.Filled.BrokenImage,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        if (duration != null) {
            // The preview keeps its size, so the largest fonts would cover it.
            BarFontScale {
                Text(
                    duration,
                    style =
                        MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = Color.White,
                    modifier =
                        Modifier.align(Alignment.BottomEnd)
                            .padding(6.dp)
                            .background(Color.Black.copy(alpha = 0.75f), RoundedCornerShape(6.dp))
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                            // Already part of the description of the preview.
                            .clearAndSetSemantics {},
                )
            }
        }
    }
}

/** Play symbol on a dark circle, which stands out from any picture. */
@Composable
internal fun PlayBadge(size: Int, modifier: Modifier = Modifier) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.size(size.dp).background(Color.Black.copy(alpha = 0.65f), CircleShape),
    ) {
        Icon(
            Icons.Filled.PlayArrow,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size((size * 0.65f).dp),
        )
    }
}
