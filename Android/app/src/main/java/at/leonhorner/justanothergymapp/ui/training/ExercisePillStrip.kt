package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.stepTarget
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ExerciseReorderLayout
import at.leonhorner.justanothergymapp.training.PillBounds
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.exercises.MainImageView
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

private val PILL_SPACING = 8.dp
private val PILL_MAX_WIDTH = 190.dp
private val PILL_MAX_WIDTH_LARGE_FONT = 280.dp
private val IMAGE_SIDE = 52.dp
private val IMAGE_SIDE_MAXIMUM = 76.dp
private val AUTO_SCROLL_EDGE = 48.dp
private val AUTO_SCROLL_STEP = 6.dp
private const val SHIFT_MILLIS = 180

/**
 * Live state while a pill is dragged. [grabX] is the finger position inside the pill when the drag
 * began.
 */
private data class PillDrag(
    val itemId: UUID,
    val sourceIndex: Int,
    val grabX: Float,
    val translation: Float = 0f,
    val targetIndex: Int = sourceIndex,
)

/**
 * Exercises of the running workout by name or main image. Tap selects, long press and drag reorders
 * with a live preview, long press without dragging opens the same actions as a menu. TalkBack
 * offers them as custom actions.
 */
@Composable
fun ExercisePillStrip(
    controller: ActiveWorkoutController,
    exerciseNames: Map<UUID, String>,
    variantLabel: (UUID?) -> String?,
    mediaStorage: LocalMediaStorage,
    /** Variants in here are shown by their image instead of their name. */
    mainImages: Map<UUID, MainImage>,
    completedBackground: Color,
    completedForeground: Color,
    onSelect: (Int) -> Unit,
    onRemove: (Int) -> Unit,
    onLinkSuperset: (Int) -> Unit,
    onAddExercise: () -> Unit,
) {
    val workout by controller.state.collectAsState()
    val exercises = workout.exercises
    val scrollState = rememberScrollState()
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val haptics = LocalHapticFeedback.current
    val reduceMotion = rememberReduceMotion()
    val pillMaxWidth =
        (PILL_MAX_WIDTH * density.fontScale).coerceIn(PILL_MAX_WIDTH, PILL_MAX_WIDTH_LARGE_FONT)
    val spacingPx = with(density) { PILL_SPACING.toPx() }

    val bounds = remember { mutableStateMapOf<UUID, PillBounds>() }
    var drag by remember { mutableStateOf<PillDrag?>(null) }
    var menuItemId by remember { mutableStateOf<UUID?>(null) }
    var settlingItemId by remember { mutableStateOf<UUID?>(null) }
    val settleOffset = remember { Animatable(0f) }

    fun currentPillBounds() =
        controller.state.value.exercises.map { bounds[it.id] ?: PillBounds(0f, 0f) }

    fun dragBy(delta: Float) {
        val current = drag ?: return
        val translation = current.translation + delta
        val target =
            ExerciseReorderLayout.targetIndex(current.sourceIndex, translation, currentPillBounds())
        if (target != current.targetIndex)
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        drag = current.copy(translation = translation, targetIndex = target)
    }

    fun drop(touchSlop: Float) {
        val finished = drag ?: return
        drag = null
        val pills = currentPillBounds()
        val source = pills.getOrNull(finished.sourceIndex) ?: return
        val target = pills.getOrNull(finished.targetIndex) ?: return
        if (finished.targetIndex == finished.sourceIndex && abs(finished.translation) < touchSlop) {
            menuItemId = finished.itemId
            return
        }
        controller.moveExercise(finished.sourceIndex, finished.targetIndex)
        if (reduceMotion) return
        val slotLeft =
            if (finished.targetIndex > finished.sourceIndex) target.right - source.width
            else target.left
        settlingItemId = finished.itemId
        scope.launch {
            settleOffset.snapTo(source.left + finished.translation - slotLeft)
            settleOffset.animateTo(0f, tween(SHIFT_MILLIS))
            settlingItemId = null
        }
    }

    AutoScrollWhileDragging(drag, bounds, scrollState, onScrolled = ::dragBy)

    val selectedId = workout.currentExercise?.id
    val isSelectedPlaced = selectedId != null && selectedId in bounds
    LaunchedEffect(selectedId, isSelectedPlaced) {
        val pill = bounds[selectedId ?: return@LaunchedEffect] ?: return@LaunchedEffect
        val target = (pill.center - scrollState.viewportSize / 2f).roundToInt().coerceAtLeast(0)
        if (reduceMotion) scrollState.scrollTo(target) else scrollState.animateScrollTo(target)
    }

    Row(
        modifier =
            Modifier.fillMaxWidth()
                .horizontalScroll(scrollState)
                .padding(horizontal = 16.dp, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(PILL_SPACING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        exercises.forEachIndexed { index, item ->
            key(item.id) {
                val currentIndex by rememberUpdatedState(index)
                val activeDrag = drag
                val isDragged = activeDrag?.itemId == item.id
                val shift by
                    animateFloatAsState(
                        targetValue =
                            if (activeDrag == null || isDragged) {
                                0f
                            } else {
                                ExerciseReorderLayout.displacement(
                                    index = index,
                                    source = activeDrag.sourceIndex,
                                    target = activeDrag.targetIndex,
                                    draggedWidth = bounds[activeDrag.itemId]?.width ?: 0f,
                                    spacing = spacingPx,
                                )
                            },
                        animationSpec =
                            if (activeDrag == null || reduceMotion) snap() else tween(SHIFT_MILLIS),
                        label = "pillShift",
                    )

                val isSelected = index == workout.selectedExerciseIndex
                val workingSets = item.sets.filter { it.type == SetType.working }
                val doneCount = workingSets.count { it.isCompleted }
                val isDone = workingSets.isNotEmpty() && doneCount == workingSets.size
                val background =
                    when {
                        isSelected -> MaterialTheme.colorScheme.primary
                        isDone -> completedBackground
                        else -> MaterialTheme.colorScheme.surface
                    }
                val foreground =
                    when {
                        isSelected -> MaterialTheme.colorScheme.onPrimary
                        isDone -> completedForeground
                        else -> MaterialTheme.colorScheme.onSurface
                    }
                val isLinkedToPrevious =
                    item.supersetGroup != null &&
                        exercises.getOrNull(index - 1)?.supersetGroup == item.supersetGroup

                val mainImage = mainImages[item.variantId]
                val name =
                    "${controller.pillLabel(index)}. ${exerciseNames[item.exerciseId] ?: "—"}"
                val skippedText = stringResource(R.string.workout_skipped)
                val earlier = exercises.stepTarget(index, later = false)
                val later = exercises.stepTarget(index, later = true)
                val moveEarlier = stringResource(R.string.workout_move_earlier)
                val moveLater = stringResource(R.string.workout_move_later)
                val superset = stringResource(R.string.workout_superset_title)
                // An image shows neither of the names.
                val imageDescription = mainImage?.let {
                    listOfNotNull(
                            superset.takeIf { isLinkedToPrevious },
                            name,
                            variantLabel(item.variantId),
                        )
                        .joinToString(", ")
                }
                val remove = stringResource(R.string.workout_remove_exercise)

                Box(
                    modifier =
                        Modifier.onPlaced {
                                val left = it.positionInParent().x
                                val placed = PillBounds(left, left + it.size.width)
                                if (bounds[item.id] != placed) bounds[item.id] = placed
                            }
                            .zIndex(if (isDragged || settlingItemId == item.id) 1f else 0f)
                            .offset {
                                val x =
                                    when {
                                        isDragged -> drag?.translation ?: 0f
                                        drag != null -> shift
                                        settlingItemId == item.id -> settleOffset.value
                                        else -> 0f
                                    }
                                IntOffset(x.roundToInt(), 0)
                            }
                ) {
                    Row(
                        modifier =
                            // The frame and the badges of an image reach into its corners.
                            Modifier.clip(if (mainImage == null) CircleShape else RectangleShape)
                                .clickable { onSelect(index) }
                                .semantics {
                                    if (imageDescription != null)
                                        contentDescription = imageDescription
                                    selected = isSelected
                                    stateDescription =
                                        if (item.isSkipped) skippedText
                                        else "$doneCount/${workingSets.size}"
                                    customActions = buildList {
                                        earlier?.let {
                                            add(
                                                CustomAccessibilityAction(moveEarlier) {
                                                    controller.moveExercise(index, it)
                                                    true
                                                }
                                            )
                                        }
                                        later?.let {
                                            add(
                                                CustomAccessibilityAction(moveLater) {
                                                    controller.moveExercise(index, it)
                                                    true
                                                }
                                            )
                                        }
                                        add(
                                            CustomAccessibilityAction(superset) {
                                                onLinkSuperset(index)
                                                true
                                            }
                                        )
                                        add(
                                            CustomAccessibilityAction(remove) {
                                                onRemove(index)
                                                true
                                            }
                                        )
                                    }
                                }
                                // Inside the clickable so that the end of a drag does not count as
                                // a tap.
                                .pointerInput(item.id) {
                                    detectDragGesturesAfterLongPress(
                                        onDragStart = { position ->
                                            haptics.performHapticFeedback(
                                                HapticFeedbackType.LongPress
                                            )
                                            drag =
                                                PillDrag(item.id, currentIndex, grabX = position.x)
                                        },
                                        onDrag = { _, amount -> dragBy(amount.x) },
                                        onDragEnd = { drop(viewConfiguration.touchSlop) },
                                        onDragCancel = { drag = null },
                                    )
                                }
                                .graphicsLayer {
                                    val scale = if (isDragged && !reduceMotion) 1.05f else 1f
                                    scaleX = scale
                                    scaleY = scale
                                }
                                .heightIn(min = 48.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (mainImage != null) {
                            ImagePillContent(
                                storage = mediaStorage,
                                mainImage = mainImage,
                                label = controller.pillLabel(index),
                                isSelected = isSelected,
                                isDone = isDone,
                                isSkipped = item.isSkipped,
                                isLinkedToPrevious = isLinkedToPrevious,
                            )
                        } else {
                            TextPillContent(
                                label = name,
                                variantLabel = variantLabel(item.variantId),
                                background = background,
                                foreground = foreground,
                                isDone = isDone,
                                isSkipped = item.isSkipped,
                                isLinkedToPrevious = isLinkedToPrevious,
                                modifier = Modifier.widthIn(max = pillMaxWidth),
                            )
                        }
                    }

                    DropdownMenu(
                        expanded = menuItemId == item.id,
                        onDismissRequest = { menuItemId = null },
                    ) {
                        DropdownMenuItem(
                            text = { Text(moveEarlier) },
                            leadingIcon = {
                                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = null)
                            },
                            enabled = earlier != null,
                            onClick = {
                                menuItemId = null
                                earlier?.let { controller.moveExercise(index, it) }
                            },
                        )
                        DropdownMenuItem(
                            text = { Text(moveLater) },
                            leadingIcon = {
                                Icon(
                                    Icons.AutoMirrored.Filled.ArrowForward,
                                    contentDescription = null,
                                )
                            },
                            enabled = later != null,
                            onClick = {
                                menuItemId = null
                                later?.let { controller.moveExercise(index, it) }
                            },
                        )
                        DropdownMenuItem(
                            text = { Text(superset) },
                            leadingIcon = { Icon(Icons.Filled.Link, contentDescription = null) },
                            onClick = {
                                menuItemId = null
                                onLinkSuperset(index)
                            },
                        )
                        DropdownMenuItem(
                            text = { Text(remove) },
                            leadingIcon = { Icon(Icons.Filled.Delete, contentDescription = null) },
                            onClick = {
                                menuItemId = null
                                onRemove(index)
                            },
                        )
                    }
                }
            }
        }
        IconButton(onClick = onAddExercise) {
            Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.plans_add_exercise))
        }
    }
}

@Composable
private fun TextPillContent(
    label: String,
    variantLabel: String?,
    background: Color,
    foreground: Color,
    isDone: Boolean,
    isSkipped: Boolean,
    isLinkedToPrevious: Boolean,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            Modifier.background(background, CircleShape)
                .then(modifier)
                .heightIn(min = 48.dp)
                .padding(horizontal = 18.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        if (isLinkedToPrevious) {
            Icon(
                Icons.Filled.Link,
                contentDescription = stringResource(R.string.workout_superset_title),
                tint = foreground,
                modifier = Modifier.size(16.dp),
            )
        }
        if (isDone) {
            Icon(
                Icons.Filled.Check,
                contentDescription = null,
                tint = foreground,
                modifier = Modifier.size(16.dp),
            )
        }
        Column {
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                color = foreground,
                textDecoration = if (isSkipped) TextDecoration.LineThrough else null,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (variantLabel != null) {
                Text(
                    text = variantLabel,
                    style = MaterialTheme.typography.labelSmall,
                    color = foreground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/**
 * Selected, completed and skipped exercises differ by a frame or a symbol, not by color alone. The
 * pill around it describes it for TalkBack.
 */
@Composable
private fun ImagePillContent(
    storage: LocalMediaStorage,
    mainImage: MainImage,
    label: String,
    isSelected: Boolean,
    isDone: Boolean,
    isSkipped: Boolean,
    isLinkedToPrevious: Boolean,
) {
    val colors = MaterialTheme.colorScheme
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.clearAndSetSemantics {},
    ) {
        if (isLinkedToPrevious) {
            Icon(
                Icons.Filled.Link,
                contentDescription = null,
                tint = colors.primary,
                modifier = Modifier.padding(end = 4.dp).size(18.dp),
            )
        }
        val side =
            (IMAGE_SIDE * LocalDensity.current.fontScale).coerceIn(IMAGE_SIDE, IMAGE_SIDE_MAXIMUM)
        val frame = RoundedCornerShape(percent = 28)
        Box {
            MainImageView(
                storage,
                mainImage,
                maximumSide = side,
                modifier =
                    Modifier.border(
                            3.dp,
                            if (isSelected) colors.primary else Color.Transparent,
                            frame,
                        )
                        .padding(5.dp)
                        .size(side)
                        .alpha(if (isSkipped) 0.45f else 1f)
                        .clip(RoundedCornerShape(percent = 25)),
            )
            // The image leaves no room for larger badges.
            BarFontScale {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier =
                        Modifier.align(Alignment.BottomStart)
                            .background(
                                if (isSelected) colors.primary else colors.surface,
                                CircleShape,
                            )
                            .sizeIn(minWidth = 20.dp, minHeight = 20.dp)
                            .padding(horizontal = 5.dp),
                ) {
                    Text(
                        label,
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.Bold,
                        color = if (isSelected) colors.onPrimary else colors.onSurface,
                    )
                }
            }
            if (isDone || isSkipped) {
                Icon(
                    if (isDone) Icons.Filled.Check else Icons.Filled.SkipNext,
                    contentDescription = null,
                    tint = if (isDone) Color.White else colors.surface,
                    modifier =
                        Modifier.align(Alignment.TopEnd)
                            .size(20.dp)
                            .background(
                                if (isDone) GymThemeTokens.SolidGreen else colors.onSurfaceVariant,
                                CircleShape,
                            )
                            .padding(3.dp),
                )
            }
        }
    }
}

/**
 * Scrolls the strip while the finger rests near one of its edges and reports the distance the
 * content moved.
 */
@Composable
private fun AutoScrollWhileDragging(
    drag: PillDrag?,
    bounds: Map<UUID, PillBounds>,
    scrollState: ScrollState,
    onScrolled: (Float) -> Unit,
) {
    val latestOnScrolled by rememberUpdatedState(onScrolled)
    val density = LocalDensity.current
    val left = drag?.let { bounds[it.itemId]?.left }
    val direction by
        remember(drag, left) {
            derivedStateOf {
                if (drag == null || left == null) return@derivedStateOf 0
                val edge = with(density) { AUTO_SCROLL_EDGE.toPx() }
                val fingerX = left + drag.grabX + drag.translation - scrollState.value
                when {
                    fingerX > scrollState.viewportSize - edge -> 1
                    fingerX < edge -> -1
                    else -> 0
                }
            }
        }
    LaunchedEffect(direction) {
        if (direction == 0) return@LaunchedEffect
        val step = with(density) { AUTO_SCROLL_STEP.toPx() } * direction
        while (true) {
            val scrolled = scrollState.scrollBy(step)
            if (scrolled == 0f) break
            latestOnScrolled(scrolled)
            withFrameNanos {}
        }
    }
}
