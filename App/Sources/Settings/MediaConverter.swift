import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// What a backup with photos and videos does with the media. The files on the device never change.
struct MediaBackupOptions: Equatable, Sendable {
    var reducesVideos = false
    /// Writes photos as JPEG and videos as H.264, which other devices can show too.
    var convertsFormats = false
}

/// Writes smaller or more widely supported copies of photos and videos for a backup.
enum MediaConverter {
    /// Formats that iOS and Android show without a conversion.
    private static let supportedImageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "webp",
    ]

    /// A copy of `source` in `directory`, or nil when the original is to be used: because the options do not ask
    /// for a copy, because it would not be smaller, or because the file cannot be converted.
    static func copy(of source: URL, options: MediaBackupOptions, in directory: URL) async throws
        -> URL?
    {
        guard let type = UTType(filenameExtension: source.pathExtension) else { return nil }
        let target = directory.appendingPathComponent(UUID().uuidString)
        if type.conforms(to: .image) {
            let isSupported = supportedImageExtensions.contains(source.pathExtension.lowercased())
            guard options.convertsFormats, !isSupported else { return nil }
            return writeJPEG(of: source, to: target.appendingPathExtension("jpg"))
        }
        guard type.conforms(to: .audiovisualContent) else { return nil }
        return try await writeVideo(
            of: source,
            options: options,
            to: target.appendingPathExtension("mp4")
        )
    }

    private static func writeJPEG(of source: URL, to target: URL) -> URL? {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil),
            CGImageSourceGetCount(image) > 0,
            let destination = CGImageDestinationCreateWithURL(
                target as CFURL,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            )
        else { return nil }
        // Keeps the orientation and the other properties of the photo.
        CGImageDestinationAddImageFromSource(
            destination,
            image,
            CGImageSourceGetPrimaryImageIndex(image),
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
        )
        return CGImageDestinationFinalize(destination) ? target : nil
    }

    private static func writeVideo(of source: URL, options: MediaBackupOptions, to target: URL)
        async throws -> URL?
    {
        let asset = AVURLAsset(url: source)
        var needsConversion = false
        if options.convertsFormats {
            needsConversion = await !isH264(asset)
        }
        guard needsConversion || options.reducesVideos else { return nil }
        let preset =
            options.reducesVideos ? AVAssetExportPreset1280x720 : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            return nil
        }
        do {
            try await session.export(to: target, as: .mp4)
        } catch {
            try? FileManager.default.removeItem(at: target)
            try Task.checkCancellation()
            return nil
        }
        if !needsConversion, size(of: target) >= size(of: source) {
            try? FileManager.default.removeItem(at: target)
            return nil
        }
        return target
    }

    private static func isH264(_ asset: AVURLAsset) async -> Bool {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
            let formats = try? await track.load(.formatDescriptions)
        else { return false }
        return !formats.isEmpty && formats.allSatisfy { $0.mediaSubType == .h264 }
    }

    static func size(of file: URL) -> Int {
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        return (attributes?[.size] as? NSNumber)?.intValue ?? 0
    }
}
