package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.ImageArea
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class ImageCropTests {
    @ParameterizedTest
    @CsvSource(
        "2.0, 1.0, 0.25, 0.0, 0.5, 1.0",
        "0.5, 1.0, 0.0, 0.25, 1.0, 0.5",
        "1.0, 2.0, 0.0, 0.25, 1.0, 0.5",
        "1.0, 1.0, 0.0, 0.0, 1.0, 1.0",
    )
    fun withoutAChangeTheFrameShowsTheMiddleOfThePhoto(
        image: Double,
        frame: Double,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
    ) {
        assertEquals(ImageArea(x, y, width, height), ImageCrop.Default.visibleArea(image, frame))
    }

    @ParameterizedTest
    @CsvSource("-1.0, 0.0", "0.25, 0.0", "0.5, 0.25", "0.75, 0.5", "9.0, 0.5")
    fun theShownPartStaysInsideOfThePhoto(center: Double, start: Double) {
        val crop = ImageCrop(zoom = 2.0, centerX = center, centerY = center)

        assertEquals(ImageArea(start, start, 0.5, 0.5), crop.visibleArea(1.0, 1.0))
    }

    @ParameterizedTest
    @CsvSource("0.0, 1.0", "1.0, 1.0", "5.0, 0.2", "5.1, 0.2")
    fun theZoomStaysBetweenOneAndFive(zoom: Double, side: Double) {
        val area = ImageCrop.Default.copy(zoom = zoom).visibleArea(1.0, 1.0)

        assertEquals(side, area.width)
        assertEquals(side, area.height)
    }

    @Test
    fun draggingToTheRightShowsMoreOfTheLeftSide() {
        val crop =
            ImageCrop.Default.adjusted(zoom = 2.0, draggedX = 0.25, imageAspectRatio = 1.0)

        assertEquals(ImageCrop(zoom = 2.0, centerX = 0.375, centerY = 0.5), crop)
    }

    @Test
    fun afterDraggingBeyondTheEdgeDraggingBackMovesThePhotoAtOnce() {
        val edge = ImageCrop.Default.adjusted(zoom = 2.0, draggedX = 9.0, imageAspectRatio = 1.0)
        val back = edge.adjusted(zoom = 2.0, draggedX = -0.5, imageAspectRatio = 1.0)

        assertEquals(0.25, edge.centerX)
        assertEquals(0.5, back.centerX)
    }

    @Test
    fun zoomingOutAtAnEdgeKeepsThePhotoInTheFrame() {
        val crop =
            ImageCrop(zoom = 4.0, centerX = 0.125, centerY = 0.125)
                .adjusted(zoom = 0.5, imageAspectRatio = 2.0)

        assertEquals(ImageCrop(zoom = 1.0, centerX = 0.25, centerY = 0.5), crop)
    }
}
