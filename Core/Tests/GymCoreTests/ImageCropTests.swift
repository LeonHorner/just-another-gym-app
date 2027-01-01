import Testing

@testable import GymCore

@Suite("Crop of a photo")
struct ImageCropTests {
    @Test(
        "without a change the frame shows the middle of the photo",
        arguments: [
            (2.0, 1.0, ImageArea(x: 0.25, y: 0, width: 0.5, height: 1)),
            (0.5, 1.0, ImageArea(x: 0, y: 0.25, width: 1, height: 0.5)),
            (1.0, 2.0, ImageArea(x: 0, y: 0.25, width: 1, height: 0.5)),
            (1.0, 1.0, ImageArea(x: 0, y: 0, width: 1, height: 1)),
        ]
    )
    func middle(image: Double, frame: Double, area: ImageArea) {
        #expect(ImageCrop().visibleArea(imageAspectRatio: image, frameAspectRatio: frame) == area)
    }

    @Test("zoom 2 shows half of the width and height around the center")
    func zoom() {
        let crop = ImageCrop(zoom: 2, centerX: 0.5, centerY: 0.25)

        #expect(
            crop.visibleArea(imageAspectRatio: 1, frameAspectRatio: 1)
                == ImageArea(x: 0.25, y: 0, width: 0.5, height: 0.5)
        )
    }

    @Test(
        "the shown part stays inside of the photo",
        arguments: [
            (-1.0, 0.0), (0.0, 0.0), (0.25, 0.0), (0.5, 0.25), (0.75, 0.5), (1.0, 0.5), (9.0, 0.5),
        ]
    )
    func staysInside(center: Double, start: Double) {
        let crop = ImageCrop(zoom: 2, centerX: center, centerY: center)

        #expect(
            crop.visibleArea(imageAspectRatio: 1, frameAspectRatio: 1)
                == ImageArea(x: start, y: start, width: 0.5, height: 0.5)
        )
    }

    @Test(
        "the zoom stays between 1 and 5",
        arguments: [(0.0, 1.0), (1.0, 1.0), (5.0, 0.2), (5.1, 0.2)]
    )
    func limitsZoom(zoom: Double, side: Double) {
        let area = ImageCrop(zoom: zoom).visibleArea(imageAspectRatio: 1, frameAspectRatio: 1)

        #expect(area.width == side)
        #expect(area.height == side)
    }

    @Test("dragging to the right shows more of the left side")
    func drags() {
        let crop = ImageCrop(zoom: 2).adjusted(zoom: 2, draggedX: 0.25, imageAspectRatio: 1)

        #expect(crop == ImageCrop(zoom: 2, centerX: 0.375, centerY: 0.5))
    }

    @Test("after dragging beyond the edge, dragging back moves the photo at once")
    func dragsBackFromTheEdge() {
        let edge = ImageCrop(zoom: 2).adjusted(zoom: 2, draggedX: 9, imageAspectRatio: 1)
        let back = edge.adjusted(zoom: 2, draggedX: -0.5, imageAspectRatio: 1)

        #expect(edge.centerX == 0.25)
        #expect(back.centerX == 0.5)
    }

    @Test("zooming out at an edge keeps the photo in the frame")
    func zoomsOut() {
        let crop = ImageCrop(zoom: 4, centerX: 0.125, centerY: 0.125)
            .adjusted(zoom: 0.5, imageAspectRatio: 2)

        #expect(crop == ImageCrop(zoom: 1, centerX: 0.25, centerY: 0.5))
    }
}
