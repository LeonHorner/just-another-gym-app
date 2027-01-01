package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ZoomIn
import androidx.compose.material.icons.filled.ZoomOut
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import kotlin.math.min
import kotlin.math.roundToInt

private const val STEP = 0.1

/** Chooses which part of the main image is shown. The photo itself is not changed. */
@Composable
fun MainImageCropSheet(
    storage: LocalMediaStorage,
    mainImage: MainImage,
    onSave: (ImageCrop) -> Unit,
    onDismiss: () -> Unit,
) {
    var crop by remember { mutableStateOf(mainImage.crop) }
    val loaded = rememberMediaPreview(storage, mainImage.filename, MAIN_IMAGE_MAXIMUM_PIXELS)
    val image = remember(loaded) { loaded.preview?.image?.asImageBitmap() }

    GymFullScreenSheet(
        title = stringResource(R.string.main_image_section),
        onDismiss = onDismiss,
        closeLabel = stringResource(R.string.common_cancel),
        hasUnsavedChanges = crop != mainImage.crop,
        actions = {
            TextButton(
                enabled = image != null,
                onClick = {
                    onSave(crop)
                    onDismiss()
                },
            ) {
                Text(stringResource(R.string.common_done), fontWeight = FontWeight.SemiBold)
            }
        },
    ) { innerPadding ->
        if (image == null) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.fillMaxSize().padding(innerPadding),
            ) {
                if (loaded.isLoading) CircularProgressIndicator()
                else Text(stringResource(R.string.media_not_readable))
            }
        } else {
            Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
                CropArea(image, crop, onChange = { crop = it })
                CropControls(image, crop, onChange = { crop = it })
            }
        }
    }
}

private val ImageBitmap.aspectRatio: Double
    get() = width.toDouble() / height

/** Side of the square frame within an area of this size. */
private fun Density.frameSide(size: Size): Float =
    (min(size.width, size.height) - 32.dp.toPx()).coerceAtLeast(1f)

/** The photo behind a frame. Everything outside of the frame is dimmed. */
@Composable
private fun CropArea(image: ImageBitmap, crop: ImageCrop, onChange: (ImageCrop) -> Unit) {
    val currentCrop by rememberUpdatedState(crop)
    val currentOnChange by rememberUpdatedState(onChange)
    val description = stringResource(R.string.main_image_section)
    val moves =
        listOf(
            stringResource(R.string.main_image_show_left) to Offset(1f, 0f),
            stringResource(R.string.main_image_show_right) to Offset(-1f, 0f),
            stringResource(R.string.main_image_show_top) to Offset(0f, 1f),
            stringResource(R.string.main_image_show_bottom) to Offset(0f, -1f),
        )
    Canvas(
        modifier =
            Modifier.fillMaxWidth()
                .height(360.dp)
                .background(Color.Black)
                .clipToBounds()
                .semantics {
                    contentDescription = description
                    customActions = moves.map { (label, direction) ->
                        CustomAccessibilityAction(label) {
                            currentOnChange(
                                currentCrop.adjusted(
                                    zoom = currentCrop.zoom,
                                    draggedX = direction.x * STEP,
                                    draggedY = direction.y * STEP,
                                    imageAspectRatio = image.aspectRatio,
                                )
                            )
                            true
                        }
                    }
                }
                .pointerInput(image) {
                    detectTransformGestures { _, pan, zoom, _ ->
                        val side = frameSide(Size(size.width.toFloat(), size.height.toFloat()))
                        currentOnChange(
                            currentCrop.adjusted(
                                zoom = currentCrop.zoom * zoom,
                                draggedX = (pan.x / side).toDouble(),
                                draggedY = (pan.y / side).toDouble(),
                                imageAspectRatio = image.aspectRatio,
                            )
                        )
                    }
                }
    ) {
        val side = frameSide(size)
        val frame =
            Rect(Offset((size.width - side) / 2, (size.height - side) / 2), Size(side, side))
        val area = crop.visibleArea(image.aspectRatio, frameAspectRatio = 1.0)
        val width = side / area.width
        val height = side / area.height
        drawImage(
            image,
            dstOffset =
                IntOffset(
                    (frame.left - area.x * width).roundToInt(),
                    (frame.top - area.y * height).roundToInt(),
                ),
            dstSize = IntSize(width.roundToInt(), height.roundToInt()),
        )
        val corners = CornerRadius(side * 0.25f)
        val outside =
            Path().apply {
                fillType = PathFillType.EvenOdd
                addRect(Rect(Offset.Zero, size))
                addRoundRect(RoundRect(frame, corners))
            }
        drawPath(outside, Color.Black.copy(alpha = 0.6f))
        drawRoundRect(
            Color.White,
            topLeft = frame.topLeft,
            size = frame.size,
            cornerRadius = corners,
            style = Stroke(2.dp.toPx()),
        )
    }
}

@Composable
private fun CropControls(image: ImageBitmap, crop: ImageCrop, onChange: (ImageCrop) -> Unit) {
    val zoomLabel = stringResource(R.string.main_image_zoom)
    Column(
        modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(Icons.Filled.ZoomOut, contentDescription = null)
            Slider(
                value = crop.zoom.toFloat(),
                onValueChange = {
                    onChange(
                        crop.adjusted(
                            zoom = it.toDouble(),
                            imageAspectRatio = image.aspectRatio,
                        )
                    )
                },
                valueRange = ImageCrop.MINIMUM_ZOOM.toFloat()..ImageCrop.MAXIMUM_ZOOM.toFloat(),
                modifier =
                    Modifier.weight(1f).semantics {
                        contentDescription = zoomLabel
                        stateDescription = "${(crop.zoom * 100).roundToInt()} %"
                    },
            )
            Icon(Icons.Filled.ZoomIn, contentDescription = null)
        }
        Text(
            stringResource(R.string.main_image_gesture_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
        GymSectionCard(header = stringResource(R.string.main_image_preview)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(18.dp),
                modifier = Modifier.clearAndSetSemantics {},
            ) {
                CroppedImage(
                    image,
                    crop,
                    Modifier.size(54.dp).clip(RoundedCornerShape(percent = 25)),
                )
                CroppedImage(
                    image,
                    crop,
                    Modifier.widthIn(max = 200.dp)
                        .fillMaxWidth()
                        .aspectRatio(MAIN_IMAGE_BANNER_ASPECT_RATIO)
                        .clip(RoundedCornerShape(14.dp)),
                )
            }
        }
        TextButton(
            enabled = crop != ImageCrop.Default,
            onClick = { onChange(ImageCrop.Default) },
        ) {
            Text(stringResource(R.string.main_image_reset))
        }
    }
}
