import Foundation
import GymCore
import Testing
import UIKit

@testable import JustAnotherGymApp

@Suite("Photos and videos of a variant")
struct VariantMediaTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func write(_ data: Data, as filename: String) throws -> VariantMediaFile {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: filename)
        try data.write(to: url)
        return VariantMediaFile(filename: filename, url: url)
    }

    @Test(
        "a video is recognized by its extension",
        arguments: [
            ("a.jpg", false), ("a.heic", false), ("a.mov", true), ("a.MP4", true), ("a.3gp", true),
            ("a", false),
        ]
    )
    func recognizesVideos(filename: String, isVideo: Bool) {
        #expect(VariantMediaFile(filename: filename, url: nil).isVideo == isVideo)
    }

    @Test("a large photo is read in the size that is needed")
    func reducesPhotos() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200), format: format)
            .jpegData(withCompressionQuality: 0.9) { context in
                context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
            }
        let file = try write(photo, as: "photo.jpg")

        let preview = try #require(await MediaPreview.load(file, maximumPixelSize: 100))

        #expect(preview.image.size == CGSize(width: 100, height: 50))
        #expect(preview.formattedDuration == nil)
    }

    @Test("a damaged file has no preview", arguments: ["damaged.jpg", "damaged.mov"])
    func damagedFile(filename: String) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try write(Data("no picture".utf8), as: filename)

        #expect(await MediaPreview.load(file, maximumPixelSize: 100) == nil)
    }

    @Test(
        "the length of a video is shown in minutes and seconds",
        arguments: [(0, "0:00"), (12, "0:12"), (59, "0:59"), (60, "1:00")]
    )
    func formatsDuration(seconds: Int, shown: String) {
        let preview = MediaPreview(image: UIImage(), duration: .seconds(seconds))

        #expect(preview.formattedDuration == shown)
    }

    @Test("a recorded video is copied with its content and format")
    func storesRecording() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let recording = try #require(try write(Data("a video".utf8), as: "recording.MOV").url)

        let filename = try LocalMediaStorage.save(contentsOf: recording)
        defer { LocalMediaStorage.delete(filename: filename) }

        let stored = VariantMediaFile(stored: filename)
        #expect(stored.isVideo)
        #expect(try Data(contentsOf: #require(stored.url)) == Data("a video".utf8))
    }

    @Test("only files that exist on the device are shown")
    @MainActor
    func leavesOutMissingFiles() throws {
        let filename = try LocalMediaStorage.save(data: Data("photo".utf8), fileExtension: "jpg")
        defer { LocalMediaStorage.delete(filename: filename) }
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true)
        )
        let exercise = store.saveExercise(Exercise(name: "Chest Press"))
        let variant = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine"),
            localMediaFilenames: ["missing.jpg", filename]
        )

        #expect(store.mediaFiles(of: variant.id).map(\.filename) == [filename])
    }

    @Test("deleting all data keeps the files when it cannot be stored")
    @MainActor
    func keepsFilesOfFailedDeletion() throws {
        let fixture = FailingStoreFixture()
        defer { fixture.remove() }
        let filename = try LocalMediaStorage.save(data: Data("photo".utf8), fileExtension: "jpg")
        defer { LocalMediaStorage.delete(filename: filename) }
        let writable = try fixture.makeWritableStore()
        let exercise = writable.saveExercise(Exercise(name: "Chest Press"))
        let variant = writable.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine"),
            localMediaFilenames: [filename]
        )
        let store = try fixture.makeFailingStore()

        store.deleteAllData()

        #expect(store.lastError != nil)
        #expect(store.mediaFiles(of: variant.id).map(\.filename) == [filename])
    }

    /// An edit that replaces the only photo of a stored variant.
    @MainActor
    private func replacePhoto(
        in fixture: FailingStoreFixture,
        failing: Bool
    ) throws -> (saved: Variant?, hasFormerPhoto: Bool, hasNewPhoto: Bool) {
        let former = try LocalMediaStorage.save(data: Data("old".utf8), fileExtension: "jpg")
        let new = try LocalMediaStorage.save(data: Data("new".utf8), fileExtension: "jpg")
        defer { [former, new].forEach(LocalMediaStorage.delete(filename:)) }
        let writable = try fixture.makeWritableStore()
        let exercise = writable.saveExercise(Exercise(name: "Chest Press"))
        let variant = writable.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine"),
            localMediaFilenames: [former]
        )
        var attachments = AttachmentDraft(saved: [former])
        attachments.remove(former)
        attachments.add(new)
        let store = failing ? try fixture.makeFailingStore() : writable

        let saved = store.saveVariant(variant, attachments: attachments)

        return (
            saved,
            LocalMediaStorage.url(for: former) != nil,
            LocalMediaStorage.url(for: new) != nil
        )
    }

    @Test("a stored edit deletes the removed photo, a failed one only the added photo")
    @MainActor
    func deletesObsoleteFilesOfAnEdit() throws {
        let fixture = FailingStoreFixture()
        defer { fixture.remove() }

        let failed = try replacePhoto(in: fixture, failing: true)
        #expect(failed.saved == nil)
        #expect(failed.hasFormerPhoto)
        #expect(!failed.hasNewPhoto)

        let stored = try replacePhoto(in: fixture, failing: false)
        #expect(stored.saved != nil)
        #expect(!stored.hasFormerPhoto)
        #expect(stored.hasNewPhoto)
    }
}
