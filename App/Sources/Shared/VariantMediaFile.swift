import AVFoundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// A photo or video of a variant, as shown in the app.
struct VariantMediaFile: Identifiable, Equatable, Sendable {
    let filename: String
    /// Nil when the file is missing.
    let url: URL?

    var id: String { filename }

    var isVideo: Bool {
        let type = UTType(filenameExtension: (filename as NSString).pathExtension)
        return type?.conforms(to: .audiovisualContent) ?? false
    }

    init(filename: String, url: URL?) {
        self.filename = filename
        self.url = url
    }

    /// The file as stored on the device.
    init(stored filename: String) {
        self.init(filename: filename, url: LocalMediaStorage.url(for: filename))
    }

    /// Names the kind of the file and its place among `count` files.
    func label(number: Int, of count: Int) -> String {
        isVideo
            ? String(appLocalized: "Video \(number) of \(count)")
            : String(appLocalized: "Photo \(number) of \(count)")
    }
}

/// What a file looks like: the photo or the first picture of a video.
struct MediaPreview: Sendable {
    let image: UIImage
    /// Nil for a photo.
    let duration: Duration?

    /// "0:12" for a video of twelve seconds.
    var formattedDuration: String? {
        duration?.formatted(
            .time(pattern: .minuteSecond).locale(AppFormatting.dateLocale)
        )
    }

    /// Reads the file no larger than needed, because a photo of the camera takes about 50 MB in full size.
    /// Returns nil when the file is missing or cannot be read.
    @concurrent
    static func load(_ file: VariantMediaFile, maximumPixelSize: Int) async -> MediaPreview? {
        guard let url = file.url else { return nil }
        return file.isVideo
            ? await loadVideo(url, maximumPixelSize: maximumPixelSize)
            : loadPhoto(url, maximumPixelSize: maximumPixelSize)
    }

    private static func loadPhoto(_ url: URL, maximumPixelSize: Int) -> MediaPreview? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Applies the orientation of the photo.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source,
                CGImageSourceGetPrimaryImageIndex(source),
                options as CFDictionary
            )
        else { return nil }
        return MediaPreview(image: UIImage(cgImage: image), duration: nil)
    }

    private static func loadVideo(_ url: URL, maximumPixelSize: Int) async -> MediaPreview? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maximumPixelSize, height: maximumPixelSize)
        guard let image = try? await generator.image(at: .zero).image,
            let duration = try? await asset.load(.duration)
        else { return nil }
        return MediaPreview(
            image: UIImage(cgImage: image),
            duration: .seconds(duration.seconds.isFinite ? duration.seconds : 0)
        )
    }
}
