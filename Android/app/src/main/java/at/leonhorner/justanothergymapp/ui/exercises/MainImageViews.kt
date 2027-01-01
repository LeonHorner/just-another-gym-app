package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BrokenImage
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.coerceAtMost
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import java.util.UUID
import kotlin.math.roundToInt

internal const val MAIN_IMAGE_MAXIMUM_PIXELS = 2400
internal const val MAIN_IMAGE_BANNER_ASPECT_RATIO = 1.6f

/** The main images of the variants that have one. */
@Composable
fun rememberMainImages(store: GymStore): Map<UUID, MainImage> {
    val state by store.state.collectAsState()
    return remember(state.mainImageByVariant) { store.availableMainImages() }
}

/** Fills its frame with the part of a photo that [crop] chooses. */
@Composable
internal fun CroppedImage(image: ImageBitmap, crop: ImageCrop, modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val frame = IntSize(size.width.roundToInt(), size.height.roundToInt())
        if (frame.width == 0 || frame.height == 0) return@Canvas
        val area =
            crop.visibleArea(
                imageAspectRatio = image.width.toDouble() / image.height,
                frameAspectRatio = frame.width.toDouble() / frame.height,
            )
        drawImage(
            image,
            srcOffset =
                IntOffset(
                    (area.x * image.width).roundToInt(),
                    (area.y * image.height).roundToInt(),
                ),
            srcSize =
                IntSize(
                    (area.width * image.width).roundToInt().coerceAtLeast(1),
                    (area.height * image.height).roundToInt().coerceAtLeast(1),
                ),
            dstSize = frame,
        )
    }
}

/** The main image of a variant, read from the device. Fills its frame. */
@Composable
fun MainImageView(
    storage: LocalMediaStorage,
    mainImage: MainImage,
    /** Longer side of the frame, which decides in which size the photo is read. */
    maximumSide: Dp,
    modifier: Modifier = Modifier,
) {
    // Twice the side, because the shorter side of a wide photo has to fill the frame.
    val pixels =
        with(LocalDensity.current) { (maximumSide * 2).toPx() * mainImage.crop.zoom }.roundToInt()
    val loaded =
        rememberMediaPreview(
            storage,
            mainImage.filename,
            pixels.coerceAtMost(MAIN_IMAGE_MAXIMUM_PIXELS),
        )
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.background(MaterialTheme.colorScheme.surfaceVariant),
    ) {
        val preview = loaded.preview
        if (preview != null) {
            CroppedImage(
                remember(preview) { preview.image.asImageBitmap() },
                mainImage.crop,
                Modifier.fillMaxSize(),
            )
        } else if (!loaded.isLoading) {
            Icon(
                Icons.Filled.BrokenImage,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/**
 * Small main image next to the name of a variant or exercise, which says everything a screen reader
 * needs.
 */
@Composable
fun MainImageThumbnail(
    storage: LocalMediaStorage,
    mainImage: MainImage,
    modifier: Modifier = Modifier,
    size: Dp = 46.dp,
) {
    val side = (size * LocalDensity.current.fontScale).coerceAtMost(80.dp)
    MainImageView(
        storage,
        mainImage,
        maximumSide = side,
        modifier = modifier.size(side).clip(RoundedCornerShape(percent = 25)),
    )
}

/** A variant with its main image, as shown large at the top of the details. */
data class MainImageBannerItem(val variantId: UUID, val title: String, val mainImage: MainImage)

/**
 * The main images of variants in large. Swiping leads to the next variant, a tap opens the whole
 * photo.
 */
@Composable
fun MainImageBanner(
    storage: LocalMediaStorage,
    items: List<MainImageBannerItem>,
    modifier: Modifier = Modifier,
) {
    var opened by remember { mutableStateOf<String?>(null) }
    val pagerState = rememberPagerState { items.size }
    Box(modifier = modifier.fillMaxWidth().clip(MaterialTheme.shapes.large)) {
        HorizontalPager(
            pagerState,
            modifier = Modifier.aspectRatio(MAIN_IMAGE_BANNER_ASPECT_RATIO),
            key = { items[it].variantId },
        ) { page ->
            val item = items[page]
            val description = stringResource(R.string.main_image_of, item.title)
            Box(
                modifier =
                    Modifier.fillMaxSize()
                        .clickable(role = Role.Button) { opened = item.mainImage.filename }
                        .semantics { contentDescription = description }
            ) {
                MainImageView(storage, item.mainImage, maximumSide = 400.dp, Modifier.fillMaxSize())
                Text(
                    item.title,
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier =
                        Modifier.align(Alignment.BottomStart)
                            .fillMaxWidth()
                            .background(
                                Brush.verticalGradient(
                                    0f to Color.Transparent,
                                    0.5f to Color.Black.copy(alpha = 0.75f),
                                )
                            )
                            .padding(
                                start = 16.dp,
                                end = if (items.size > 1) 72.dp else 16.dp,
                                top = 28.dp,
                                bottom = 12.dp,
                            )
                            // Already part of the description of the picture.
                            .clearAndSetSemantics {},
                )
            }
        }
        if (items.size > 1) {
            Row(
                modifier = Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = 18.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                repeat(items.size) { index ->
                    val alpha = if (index == pagerState.currentPage) 1f else 0.45f
                    Box(Modifier.size(7.dp).background(Color.White.copy(alpha), CircleShape))
                }
            }
        }
    }
    opened?.let { filename ->
        VariantMediaViewer(storage, listOf(filename), filename, onDismiss = { opened = null })
    }
}
