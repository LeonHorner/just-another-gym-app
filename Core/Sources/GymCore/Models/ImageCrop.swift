import Foundation

/// The part of a photo that is shown where the whole photo does not fit. The photo itself stays as it is.
public struct ImageCrop: Codable, Sendable, Equatable {
    public static let zoomRange = 1.0...5.0

    /// 1 shows as much as fits into the frame.
    public var zoom: Double
    /// Middle of the shown part as a share of the width, from 0 at the left to 1 at the right.
    public var centerX: Double
    /// Middle of the shown part as a share of the height, from 0 at the top to 1 at the bottom.
    public var centerY: Double

    public init(zoom: Double = 1, centerX: Double = 0.5, centerY: Double = 0.5) {
        self.zoom = zoom
        self.centerX = centerX
        self.centerY = centerY
    }

    /// The part of an image that fills a frame, as shares of the width and height of the image. It never reaches
    /// beyond the image, whatever the center is. Aspect ratios are width divided by height.
    public func visibleArea(imageAspectRatio: Double, frameAspectRatio: Double) -> ImageArea {
        let relation = frameAspectRatio / imageAspectRatio
        let zoom = zoom.clamped(to: Self.zoomRange)
        let width = min(1, relation) / zoom
        let height = min(1, 1 / relation) / zoom
        return ImageArea(
            x: (centerX - width / 2).clamped(to: 0...(1 - width)),
            y: (centerY - height / 2).clamped(to: 0...(1 - height)),
            width: width,
            height: height
        )
    }

    /// The crop after the image was zoomed and dragged in a square frame. The distances are shares of the side of
    /// the frame.
    public func adjusted(
        zoom: Double,
        draggedX: Double = 0,
        draggedY: Double = 0,
        imageAspectRatio: Double
    ) -> ImageCrop {
        var crop = ImageCrop(
            zoom: zoom.clamped(to: Self.zoomRange),
            centerX: centerX,
            centerY: centerY
        )
        let area = crop.visibleArea(imageAspectRatio: imageAspectRatio, frameAspectRatio: 1)
        crop.centerX = area.x + area.width / 2 - draggedX * area.width
        crop.centerY = area.y + area.height / 2 - draggedY * area.height
        // Starting the next drag from a middle outside of the image would seem to do nothing.
        let moved = crop.visibleArea(imageAspectRatio: imageAspectRatio, frameAspectRatio: 1)
        crop.centerX = moved.x + moved.width / 2
        crop.centerY = moved.y + moved.height / 2
        return crop
    }
}

/// A part of an image as shares of its width and height.
public struct ImageArea: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

extension Double {
    fileprivate func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
