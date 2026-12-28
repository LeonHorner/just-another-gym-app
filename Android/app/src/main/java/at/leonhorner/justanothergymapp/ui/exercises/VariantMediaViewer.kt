package at.leonhorner.justanothergymapp.ui.exercises

import android.app.Activity
import android.media.AudioManager
import android.widget.VideoView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MediaPreview
import at.leonhorner.justanothergymapp.ui.components.GymFullScreen
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.io.File
import java.time.Duration
import kotlinx.coroutines.delay

private const val MAXIMUM_ZOOM = 4f
private const val DOUBLE_TAP_ZOOM = 2.5f
private const val MAXIMUM_PHOTO_SIZE = 3000

/** Shows photos and videos in full size, starting with [initial]. Swiping leads to the next one. */
@Composable
fun VariantMediaViewer(
    storage: LocalMediaStorage,
    filenames: List<String>,
    initial: String,
    onDismiss: () -> Unit,
) {
    GymFullScreen(onBack = onDismiss) {
        // Always dark, so that nothing outshines the picture.
        JustAnotherGymAppTheme(darkTheme = true) {
            LightStatusBarIcons()
            val pagerState =
                rememberPagerState(initialPage = filenames.indexOf(initial).coerceAtLeast(0)) {
                    filenames.size
                }
            Column(
                modifier =
                    Modifier.fillMaxSize()
                        .background(Color.Black)
                        .statusBarsPadding()
                        .navigationBarsPadding()
            ) {
                Box(modifier = Modifier.fillMaxWidth().padding(4.dp)) {
                    IconButton(onClick = onDismiss, modifier = Modifier.size(48.dp)) {
                        Icon(
                            Icons.Filled.Close,
                            contentDescription = stringResource(R.string.common_close),
                            tint = Color.White,
                        )
                    }
                    if (filenames.size > 1) {
                        Text(
                            stringResource(
                                R.string.media_position,
                                pagerState.currentPage + 1,
                                filenames.size,
                            ),
                            style = MaterialTheme.typography.titleMedium,
                            color = Color.White,
                            modifier = Modifier.align(Alignment.Center),
                        )
                    }
                }
                HorizontalPager(pagerState, modifier = Modifier.weight(1f)) { page ->
                    MediaPage(
                        storage = storage,
                        filename = filenames[page],
                        label = mediaLabel(filenames[page], page + 1, filenames.size),
                        isShown = pagerState.settledPage == page,
                        // The tap on its preview already asked for the video.
                        startsPlaying = filenames[page] == initial,
                    )
                }
                if (filenames.size > 1) PageDots(pagerState.currentPage, filenames.size)
            }
        }
    }
}

/** The icons of the status bar are dark in the light appearance and would vanish on black. */
@Composable
private fun LightStatusBarIcons() {
    val view = LocalView.current
    val window = (LocalContext.current as? Activity)?.window ?: return
    DisposableEffect(window) {
        val controller = WindowCompat.getInsetsController(window, view)
        val hadDarkStatusIcons = controller.isAppearanceLightStatusBars
        val hadDarkNavigationIcons = controller.isAppearanceLightNavigationBars
        controller.isAppearanceLightStatusBars = false
        controller.isAppearanceLightNavigationBars = false
        onDispose {
            controller.isAppearanceLightStatusBars = hadDarkStatusIcons
            controller.isAppearanceLightNavigationBars = hadDarkNavigationIcons
        }
    }
}

/** The bar above already says which page is shown. */
@Composable
private fun PageDots(current: Int, count: Int) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        repeat(count) { index ->
            Box(
                Modifier.size(8.dp)
                    .background(
                        Color.White.copy(alpha = if (index == current) 1f else 0.4f),
                        CircleShape,
                    )
            )
        }
    }
}

@Composable
private fun MediaPage(
    storage: LocalMediaStorage,
    filename: String,
    label: String,
    isShown: Boolean,
    startsPlaying: Boolean,
) {
    val loaded = rememberMediaPreview(storage, filename, MAXIMUM_PHOTO_SIZE)
    val preview = loaded.preview
    val file = remember(filename) { storage.fileFor(filename) }
    Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
        when {
            loaded.isLoading -> CircularProgressIndicator()
            preview == null || file == null -> MediaErrorText()
            LocalMediaStorage.isVideo(filename) ->
                VideoPage(file, preview, label, isShown, startsPlaying)
            else -> ZoomableImage(preview, label, isShown)
        }
    }
}

@Composable
private fun MediaErrorText() {
    Text(
        stringResource(R.string.media_not_readable),
        color = Color.White,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(24.dp),
    )
}

/** A photo that is enlarged by pinching or a double tap. */
@Composable
private fun ZoomableImage(preview: MediaPreview, label: String, isShown: Boolean) {
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }

    fun PointerInputScope.zoomTo(newScale: Float, newOffset: Offset) {
        scale = newScale.coerceIn(1f, MAXIMUM_ZOOM)
        val maximumX = size.width * (scale - 1) / 2
        val maximumY = size.height * (scale - 1) / 2
        offset =
            Offset(
                newOffset.x.coerceIn(-maximumX, maximumX),
                newOffset.y.coerceIn(-maximumY, maximumY),
            )
    }

    // Leaving the page returns to the whole photo.
    LaunchedEffect(isShown) {
        if (!isShown) {
            scale = 1f
            offset = Offset.Zero
        }
    }
    Image(
        bitmap = remember(preview) { preview.image.asImageBitmap() },
        contentDescription = label,
        contentScale = ContentScale.Fit,
        modifier =
            Modifier.fillMaxSize()
                .clipToBounds()
                .pointerInput(Unit) {
                    detectTapGestures(
                        onDoubleTap = { position ->
                            if (scale > 1f) {
                                zoomTo(1f, Offset.Zero)
                            } else {
                                val center = Offset(size.width / 2f, size.height / 2f)
                                zoomTo(DOUBLE_TAP_ZOOM, (center - position) * (DOUBLE_TAP_ZOOM - 1))
                            }
                        }
                    )
                }
                .pointerInput(Unit) {
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false)
                        do {
                            val event = awaitPointerEvent()
                            // One finger on the whole photo swipes to the next page.
                            if (scale > 1f || event.changes.count { it.pressed } > 1) {
                                zoomTo(
                                    scale * event.calculateZoom(),
                                    offset + event.calculatePan(),
                                )
                                event.changes.forEach { if (it.positionChanged()) it.consume() }
                            }
                        } while (event.changes.any { it.pressed })
                    }
                }
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    translationX = offset.x
                    translationY = offset.y
                },
    )
}

@Composable
private fun VideoPage(
    file: File,
    preview: MediaPreview,
    label: String,
    isShown: Boolean,
    startsPlaying: Boolean,
) {
    var view by remember { mutableStateOf<VideoView?>(null) }
    var isPlaying by remember { mutableStateOf(false) }
    var hasFailed by remember { mutableStateOf(false) }
    var position by remember { mutableIntStateOf(0) }
    // Only once, not again when the page or the app is left and opened again.
    var mayStart by remember { mutableStateOf(startsPlaying) }
    val duration = preview.duration?.toMillis()?.toInt() ?: 0

    if (hasFailed) {
        MediaErrorText()
        return
    }
    // The player is only asked, never assumed: it also stops when the app is left.
    LaunchedEffect(view) {
        val player = view ?: return@LaunchedEffect
        while (true) {
            isPlaying = player.isPlaying
            if (isPlaying) position = player.currentPosition
            delay(100)
        }
    }
    val toggle = {
        view?.let { player ->
            if (player.isPlaying) player.pause() else player.start()
            isPlaying = player.isPlaying
        }
        Unit
    }
    val toggleLabel =
        stringResource(if (isPlaying) R.string.media_pause else R.string.media_play)
    Column(modifier = Modifier.fillMaxSize()) {
        Box(
            contentAlignment = Alignment.Center,
            modifier =
                Modifier.weight(1f)
                    .fillMaxWidth()
                    .clickable(
                        onClickLabel = toggleLabel,
                        role = Role.Button,
                        onClick = toggle,
                    )
                    .semantics { contentDescription = label },
        ) {
            val picture =
                Modifier.aspectRatio(preview.image.width.toFloat() / preview.image.height)
            if (isShown) {
                AndroidView(
                    factory = { context ->
                        VideoView(context).apply {
                            // Music from other apps keeps playing during the workout.
                            setAudioFocusRequest(AudioManager.AUDIOFOCUS_NONE)
                            setOnPreparedListener {
                                // Without playing, the first picture only shows after a seek.
                                if (mayStart) start() else seekTo(1)
                                mayStart = false
                            }
                            setOnCompletionListener {
                                position = duration
                            }
                            setOnErrorListener { _, _, _ ->
                                hasFailed = true
                                true
                            }
                            setVideoPath(file.path)
                            view = this
                        }
                    },
                    onRelease = {
                        it.stopPlayback()
                        view = null
                        isPlaying = false
                        position = 0
                    },
                    modifier = picture,
                )
            } else {
                Image(
                    bitmap = remember(preview) { preview.image.asImageBitmap() },
                    contentDescription = null,
                    modifier = picture,
                )
            }
            if (!isPlaying) PlayBadge(size = 74)
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp),
        ) {
            VideoTime(position)
            val positionLabel = stringResource(R.string.media_video_position)
            Slider(
                value = position.coerceAtMost(duration).toFloat(),
                onValueChange = {
                    position = it.toInt()
                    view?.seekTo(position)
                },
                valueRange = 0f..duration.coerceAtLeast(1).toFloat(),
                modifier =
                    Modifier.weight(1f).semantics { contentDescription = positionLabel },
            )
            VideoTime(duration)
        }
    }
}

@Composable
private fun VideoTime(milliseconds: Int) {
    Text(
        formatVideoTime(Duration.ofMillis(milliseconds.toLong())),
        style = MaterialTheme.typography.bodyMedium,
        color = Color.White,
    )
}
