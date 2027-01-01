import AVFoundation
import GymCore
import Testing
import UIKit

@testable import JustAnotherGymApp

@Suite("Backup with photos and videos on the device")
struct MediaBackupArchiveTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let variantId = UUID()
    private let photoId = UUID()

    private var exportFolder: URL { folder.appending(path: "export") }
    private var importFolder: URL { folder.appending(path: "import") }

    private func makePhoto(_ content: String = "a photo", mainImage: ImageCrop? = nil) throws
        -> StoredMediaFile
    {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(photoId.uuidString).jpg")
        try Data(content.utf8).write(to: url)
        return StoredMediaFile(variantId: variantId, url: url, mainImage: mainImage)
    }

    private func makeArchive(of media: [StoredMediaFile]) async throws -> URL {
        try await MediaBackupArchive.create(
            document: Data("{}".utf8),
            media: media,
            options: MediaBackupOptions(),
            in: exportFolder,
            fileName: "backup.zip"
        )
    }

    private func writeImage(pathExtension: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // One pixel for each point, whatever the simulator uses.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 10), format: format)
            .image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 20, height: 10))
            }
        let url = folder.appending(path: "image.\(pathExtension)")
        let type = try #require(UTType(filenameExtension: pathExtension))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, try #require(image.cgImage), nil)
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    @Test("an exported file is unpacked with its content, id and variant")
    func roundTrip() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let crop = ImageCrop(zoom: 2)
        let archive = try await makeArchive(of: [makePhoto(mainImage: crop)])

        let result = try await MediaBackupArchive.unpack(
            archive,
            existingIds: [],
            into: importFolder
        )

        #expect(try MediaBackupArchive.isArchive(archive))
        #expect(result.document == Data("{}".utf8))
        #expect(result.files.map(\.id) == [photoId])
        #expect(result.files.map(\.variantId) == [variantId])
        #expect(result.files.map(\.mainImage) == [crop])
        let unpacked = importFolder.appending(path: "\(photoId.uuidString).jpg")
        #expect(try Data(contentsOf: unpacked) == Data("a photo".utf8))
    }

    @Test("a file that is on the device already is not unpacked")
    func skipsExistingFile() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = try await makeArchive(of: [makePhoto()])

        let result = try await MediaBackupArchive.unpack(
            archive,
            existingIds: [photoId],
            into: importFolder
        )

        #expect(result.files.isEmpty)
        #expect(result.skippedCount == 1)
    }

    @Test("a damaged file is reported and leaves nothing behind")
    func reportsDamagedFile() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = try await makeArchive(of: [makePhoto()])
        var data = try Data(contentsOf: archive)
        let position = try #require(data.range(of: Data("a photo".utf8))).lowerBound
        data[position] ^= 1
        try data.write(to: archive)

        await #expect(throws: ZipArchiveError.damaged) {
            try await MediaBackupArchive.unpack(archive, existingIds: [], into: importFolder)
        }
        #expect(!FileManager.default.fileExists(atPath: importFolder.path))
    }

    @Test("an export that fails leaves nothing behind")
    func failedExportIsRemoved() async throws {
        let missing = StoredMediaFile(
            variantId: variantId,
            url: folder.appending(path: "\(photoId.uuidString).jpg")
        )

        await #expect(throws: (any Error).self) {
            try await makeArchive(of: [missing])
        }
        #expect(!FileManager.default.fileExists(atPath: exportFolder.path))
    }

    @Test("a photo is only converted when that was chosen and its format needs it")
    func convertsPhotos() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let tiff = try writeImage(pathExtension: "tiff")
        let png = try writeImage(pathExtension: "png")
        let converting = MediaBackupOptions(convertsFormats: true)

        let converted = try #require(
            try await MediaConverter.copy(of: tiff, options: converting, in: folder)
        )

        #expect(converted.pathExtension == "jpg")
        #expect(UIImage(contentsOfFile: converted.path)?.size == CGSize(width: 20, height: 10))
        #expect(try await MediaConverter.copy(of: png, options: converting, in: folder) == nil)
        #expect(
            try await MediaConverter.copy(of: tiff, options: MediaBackupOptions(), in: folder)
                == nil
        )
    }

    @Test("a large video is reduced when that was chosen")
    func reducesVideos() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let video = folder.appending(path: "video.mov")
        try await writeVideo(to: video, width: 1920, height: 1080)

        let original = try await MediaConverter.copy(
            of: video,
            options: MediaBackupOptions(convertsFormats: true),
            in: folder
        )
        let reduced = try #require(
            try await MediaConverter.copy(
                of: video,
                options: MediaBackupOptions(reducesVideos: true),
                in: folder
            )
        )

        #expect(original == nil)
        let track = try #require(
            try await AVURLAsset(url: reduced).loadTracks(withMediaType: .video).first
        )
        #expect(try await track.load(.naturalSize) == CGSize(width: 1280, height: 720))
        #expect(MediaConverter.size(of: reduced) < MediaConverter.size(of: video))
    }

    /// Writes ten frames of noise as H.264, which needs a lot of space.
    private func writeVideo(to url: URL, width: Int, height: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 40_000_000],
            ]
        )
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: nil
        )
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var state: UInt32 = 1
        for frame in 0..<10 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let count = CVPixelBufferGetDataSize(pixels) / 4
            let base = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(
                to: UInt32.self
            )
            for index in 0..<count {
                state = state &* 1_664_525 &+ 1_013_904_223
                base[index] = state
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            try #require(
                adaptor.append(
                    pixels,
                    withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)
                )
            )
        }
        input.markAsFinished()
        await writer.finishWriting()
        try #require(writer.status == .completed)
    }
}

@Suite("Import of photos and videos")
@MainActor
struct MediaImportTests {
    @Test("imported media is attached to its variant once, media of an unknown variant is left out")
    func attachesMedia() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let exercise = Exercise(name: "Chest Press")
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine")
        let file = try #require(
            MediaBackupFile(id: UUID(), variantId: variant.id, fileExtension: "jpg")
        )
        let other = try #require(
            MediaBackupFile(id: UUID(), variantId: UUID(), fileExtension: "jpg")
        )
        for file in [file, other] {
            try Data("photo".utf8).write(
                to: folder.appending(path: LocalMediaStorage.filename(for: file))
            )
        }
        let media = UnpackedMediaBackup(
            document: Data(),
            files: [file, other],
            skippedCount: 0,
            directory: folder
        )
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true)
        )
        let name = LocalMediaStorage.filename(for: file)
        defer { LocalMediaStorage.delete(filename: name) }
        let snapshot = GymDataSnapshot(exercises: [exercise], variants: [variant])

        let first = store.importBackup(snapshot, media: media)
        let second = store.importBackup(snapshot, media: media)

        #expect(first == 1)
        #expect(second == 0)
        #expect(store.localMediaByVariant[variant.id]?.localFilenames == [name])
        #expect(store.storedMediaIds == [file.id])
        #expect(LocalMediaStorage.url(for: LocalMediaStorage.filename(for: other)) == nil)
    }

    @Test("an imported main image is only taken over by a variant without one")
    func importsMainImage() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true)
        )
        let exercise = store.saveExercise(Exercise(name: "Chest Press"))
        let without = store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Machine"))
        let own = MainImage(filename: "own.jpg")
        let with = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Cable"),
            localMediaFilenames: [own.filename],
            mainImage: own
        )
        let crop = ImageCrop(zoom: 2, centerX: 0.25, centerY: 0.75)
        let files = try [without, with].map {
            try #require(
                MediaBackupFile(
                    id: UUID(),
                    variantId: $0.id,
                    fileExtension: "jpg",
                    mainImage: crop
                )
            )
        }
        let names = files.map(LocalMediaStorage.filename(for:))
        defer { names.forEach(LocalMediaStorage.delete(filename:)) }
        for name in names {
            try Data("photo".utf8).write(to: folder.appending(path: name))
        }

        let count = store.importBackup(
            store.snapshot,
            media: UnpackedMediaBackup(
                document: Data(),
                files: files,
                skippedCount: 0,
                directory: folder
            )
        )

        #expect(count == 2)
        #expect(store.mainImage(of: without.id) == MainImage(filename: names[0], crop: crop))
        #expect(store.localMediaByVariant[with.id]?.mainImage == own)
        #expect(
            store.storedMediaFiles.first { $0.variantId == without.id }?.mainImage == crop
        )
    }
}
