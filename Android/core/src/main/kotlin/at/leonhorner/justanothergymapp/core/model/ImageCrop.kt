package at.leonhorner.justanothergymapp.core.model

import kotlin.math.min
import kotlinx.serialization.Serializable

/**
 * The part of a photo that is shown where the whole photo does not fit. The photo itself stays as
 * it is.
 */
@Serializable
data class ImageCrop(
    /** 1 shows as much as fits into the frame. */
    val zoom: Double,
    /** Middle of the shown part as a share of the width, from 0 at the left to 1 at the right. */
    val centerX: Double,
    /** Middle of the shown part as a share of the height, from 0 at the top to 1 at the bottom. */
    val centerY: Double,
) {
    /**
     * The part of an image that fills a frame, as shares of the width and height of the image. It
     * never reaches beyond the image, whatever the center is. Aspect ratios are width divided by
     * height.
     */
    fun visibleArea(imageAspectRatio: Double, frameAspectRatio: Double): ImageArea {
        val relation = frameAspectRatio / imageAspectRatio
        val zoom = zoom.coerceIn(MINIMUM_ZOOM, MAXIMUM_ZOOM)
        val width = min(1.0, relation) / zoom
        val height = min(1.0, 1 / relation) / zoom
        return ImageArea(
            x = (centerX - width / 2).coerceIn(0.0, 1 - width),
            y = (centerY - height / 2).coerceIn(0.0, 1 - height),
            width = width,
            height = height,
        )
    }

    /**
     * The crop after the image was zoomed and dragged in a square frame. The distances are shares
     * of the side of the frame.
     */
    fun adjusted(
        zoom: Double,
        draggedX: Double = 0.0,
        draggedY: Double = 0.0,
        imageAspectRatio: Double,
    ): ImageCrop {
        val zoomed = copy(zoom = zoom.coerceIn(MINIMUM_ZOOM, MAXIMUM_ZOOM))
        val area = zoomed.visibleArea(imageAspectRatio, frameAspectRatio = 1.0)
        val dragged =
            zoomed.copy(
                centerX = area.centerX - draggedX * area.width,
                centerY = area.centerY - draggedY * area.height,
            )
        // Starting the next drag from a middle outside of the image would seem to do nothing.
        val moved = dragged.visibleArea(imageAspectRatio, frameAspectRatio = 1.0)
        return dragged.copy(centerX = moved.centerX, centerY = moved.centerY)
    }

    companion object {
        const val MINIMUM_ZOOM = 1.0
        const val MAXIMUM_ZOOM = 5.0

        /** As much as fits into the frame, from the middle of the photo. */
        val Default = ImageCrop(zoom = 1.0, centerX = 0.5, centerY = 0.5)
    }
}

/** A part of an image as shares of its width and height. */
data class ImageArea(val x: Double, val y: Double, val width: Double, val height: Double) {
    val centerX: Double
        get() = x + width / 2

    val centerY: Double
        get() = y + height / 2
}
