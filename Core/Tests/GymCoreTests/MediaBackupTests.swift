import Foundation
import Testing

@testable import GymCore

private func exampleArchive(_ name: String) throws -> Data {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    return try Data(
        contentsOf: root.appendingPathComponent("spec/media-backup").appendingPathComponent(name)
    )
}

/// Reads `data` in parts of `size` bytes.
private func chunks(of data: Data, size: Int = 4) -> ChunkReader {
    var rest = data
    return {
        defer { rest = Data(rest.dropFirst(size)) }
        return rest.isEmpty ? nil : Data(rest.prefix(size))
    }
}

@Suite("ZIP archives")
struct ZipArchiveTests {
    private func content(of archive: ZipArchiveReader) throws -> [String: Data] {
        var result: [String: Data] = [:]
        for entry in archive.entries {
            result[entry.name] = try archive.data(of: entry, maximumSize: 10_000)
        }
        return result
    }

    private func makeArchive(with files: [(String, String)]) throws -> Data {
        var output = Data()
        var writer = ZipArchiveWriter { output.append($0) }
        for (name, text) in files {
            try writer.add(name: name) { chunks(of: Data(text.utf8)) }
        }
        try writer.finish()
        return output
    }

    @Test("writes the same bytes as another ZIP tool")
    func writesStandardArchive() throws {
        let example = try exampleArchive("stored.zip")
        let reader = try ZipArchiveReader(data: example)
        var output = Data()
        var writer = ZipArchiveWriter { output.append($0) }
        for entry in reader.entries {
            let data = try reader.data(of: entry, maximumSize: 10_000)
            try writer.add(name: entry.name) { chunks(of: data) }
        }
        try writer.finish()

        #expect(output == example)
    }

    @Test("reads back every file that was written, also an empty one and a name with an umlaut")
    func roundTrip() throws {
        let data = try makeArchive(with: [
            ("a.txt", "first file"), ("empty", ""), ("Übung.txt", "third"),
        ])

        let result = try content(of: ZipArchiveReader(data: data))

        #expect(
            result == [
                "a.txt": Data("first file".utf8), "empty": Data(), "Übung.txt": Data("third".utf8),
            ]
        )
    }

    @Test("a file that changes while it is added stops the export")
    func reportsChangedFile() {
        var writer = ZipArchiveWriter { _ in }
        var openCount = 0

        #expect(throws: ZipArchiveError.contentChanged) {
            try writer.add(name: "a.txt") {
                openCount += 1
                return chunks(of: Data("version \(openCount)".utf8))
            }
        }
    }

    @Test("a file that is no archive is reported", arguments: ["", "{\"formatVersion\":1}"])
    func reportsOtherFile(text: String) {
        #expect(throws: ZipArchiveError.notAnArchive) {
            try ZipArchiveReader(data: Data(text.utf8))
        }
    }

    @Test("an archive that was cut off is reported")
    func reportsIncompleteArchive() throws {
        let data = try makeArchive(with: [("a.txt", "first file")])

        #expect(throws: ZipArchiveError.notAnArchive) {
            try ZipArchiveReader(data: Data(data.dropLast(1)))
        }
    }

    @Test("a compressed archive is reported as unsupported")
    func reportsCompressedArchive() throws {
        let data = try exampleArchive("compressed.zip")

        #expect(throws: ZipArchiveError.unsupported) {
            try ZipArchiveReader(data: data)
        }
    }

    @Test("a changed byte in a file is found by its checksum")
    func reportsWrongChecksum() throws {
        var data = try makeArchive(with: [("a.txt", "first file")])
        data[30 + 5] ^= 1
        let reader = try ZipArchiveReader(data: data)
        let entry = try #require(reader.entries.first)

        #expect(throws: ZipArchiveError.damaged) {
            try reader.data(of: entry, maximumSize: 10_000)
        }
    }

    @Test("files that share the same bytes are rejected")
    func rejectsOverlappingFiles() throws {
        // Two files of the same length: 30 bytes header, 1 byte name and 5 bytes content each.
        var data = try makeArchive(with: [("a", "first"), ("b", "other")])
        let secondOffset = data.count - 22 - 5
        #expect(data[secondOffset] == 36)
        data[secondOffset] = 0

        #expect(throws: ZipArchiveError.damaged) {
            try ZipArchiveReader(data: data)
        }
    }

    @Test("a file larger than expected is not loaded into memory")
    func limitsSize() throws {
        let reader = try ZipArchiveReader(data: makeArchive(with: [("a", "12345")]))
        let entry = try #require(reader.entries.first)

        #expect(try reader.data(of: entry, maximumSize: 5).count == 5)
        #expect(throws: ZipArchiveError.tooLarge) {
            try reader.data(of: entry, maximumSize: 4)
        }
    }
}

@Suite("Backup with photos and videos")
struct MediaBackupTests {
    private static let variantId = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    private static let photoId = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private static let videoId = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!

    private func content(of file: MediaBackupFile, in backup: MediaBackup) throws -> String {
        var data = Data()
        try backup.forEachChunk(of: file) { data.append($0) }
        return String(decoding: data, as: UTF8.self)
    }

    private func makeArchive(manifest: String, other files: [String] = []) throws
        -> ZipArchiveReader
    {
        var output = Data()
        var writer = ZipArchiveWriter { output.append($0) }
        try writer.add(name: "backup.json") { chunks(of: Data("{}".utf8)) }
        try writer.add(name: "media.json") { chunks(of: Data(manifest.utf8)) }
        for file in files {
            try writer.add(name: file) { chunks(of: Data("content".utf8)) }
        }
        try writer.finish()
        return try ZipArchiveReader(data: output)
    }

    @Test(
        "reads the example archives of the specification",
        arguments: ["stored.zip", "written-by-java.zip"]
    )
    func readsExamples(name: String) throws {
        let backup = try MediaBackup(archive: ZipArchiveReader(data: exampleArchive(name)))

        #expect(try BackupCodec.decode(backup.document).variants.map(\.id) == [Self.variantId])
        #expect(backup.files.map(\.id) == [Self.photoId, Self.videoId])
        #expect(backup.files.map(\.variantId) == [Self.variantId, Self.variantId])
        #expect(
            try backup.files.map { try content(of: $0, in: backup) } == [
                "synthetic photo", "synthetic video",
            ]
        )
        #expect(backup.files.map(backup.size(of:)) == [15, 15])
    }

    @Test("reads back what was written, with an id that is listed twice once")
    func roundTrip() throws {
        let photo = try #require(
            MediaBackupFile(id: Self.photoId, variantId: Self.variantId, fileExtension: "HEIC")
        )
        var output = Data()
        try MediaBackup.write(
            document: Data("{}".utf8),
            files: [photo, photo],
            open: { _ in chunks(of: Data("a photo".utf8)) },
            to: { output.append($0) }
        )

        let backup = try MediaBackup(archive: ZipArchiveReader(data: output))

        #expect(backup.document == Data("{}".utf8))
        #expect(backup.files == [photo])
        #expect(photo.path == "media/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.heic")
        #expect(try content(of: photo, in: backup) == "a photo")
    }

    @Test("the main image and its crop are read back")
    func mainImage() throws {
        let crop = ImageCrop(zoom: 2, centerX: 0.25, centerY: 0.75)
        let photo = try #require(
            MediaBackupFile(
                id: Self.photoId,
                variantId: Self.variantId,
                fileExtension: "jpg",
                mainImage: crop
            )
        )
        let other = try #require(
            MediaBackupFile(id: Self.videoId, variantId: Self.variantId, fileExtension: "jpg")
        )
        var output = Data()
        try MediaBackup.write(
            document: Data("{}".utf8),
            files: [other, photo],
            open: { _ in chunks(of: Data("a photo".utf8)) },
            to: { output.append($0) }
        )

        let backup = try MediaBackup(archive: ZipArchiveReader(data: output))

        #expect(backup.files.map(\.mainImage) == [nil, crop])
    }

    @Test("an archive without a listed file, a list or a valid extension is incomplete")
    func reportsIncompleteBackup() throws {
        func manifest(_ fileExtension: String) -> String {
            """
            {"formatVersion":1,"files":[{"id":"\(Self.photoId)","variantId":"\(Self.variantId)",\
            "fileExtension":"\(fileExtension)"}]}
            """
        }
        for text in [manifest("jpg"), manifest("../x"), "[]"] {
            let archive = try makeArchive(manifest: text)
            #expect(throws: MediaBackupError.incomplete) { try MediaBackup(archive: archive) }
        }
    }

    @Test("a newer version is reported with its number")
    func reportsNewerVersion() throws {
        let archive = try makeArchive(manifest: #"{"formatVersion":2,"files":"changed"}"#)

        #expect(throws: MediaBackupError.unsupportedVersion(2)) {
            try MediaBackup(archive: archive)
        }
    }

    @Test("an import adds only files that are new and whose variant exists")
    func filesToAdd() throws {
        let backup = try MediaBackup(archive: ZipArchiveReader(data: exampleArchive("stored.zip")))

        #expect(backup.filesToAdd(existingIds: [], variantIds: [Self.variantId]).count == 2)
        #expect(
            backup.filesToAdd(existingIds: [Self.photoId], variantIds: [Self.variantId]).map(\.id)
                == [Self.videoId]
        )
        #expect(backup.filesToAdd(existingIds: [], variantIds: []).isEmpty)
    }

    @Test(
        "a file extension has one to ten letters or digits",
        arguments: [
            ("jpg", true), ("mp4", true), ("abcdefghij", true),
            ("", false), ("abcdefghijk", false), ("j.g", false), ("a/b", false), ("é", false),
        ]
    )
    func validExtensions(fileExtension: String, isValid: Bool) {
        let file = MediaBackupFile(
            id: Self.photoId,
            variantId: Self.variantId,
            fileExtension: fileExtension
        )

        #expect((file != nil) == isValid)
    }

    @Test("the id of a stored file is its name without the extension")
    func idOfStoredFile() {
        #expect(MediaBackupFile.id(ofStoredFile: "\(Self.photoId.uuidString).jpg") == Self.photoId)
        #expect(MediaBackupFile.id(ofStoredFile: "photo.jpg") == nil)
    }

    @Test("an archive is told apart from a JSON backup by its first bytes")
    func recognizesArchive() throws {
        #expect(try MediaBackup.isArchive(startingWith: exampleArchive("stored.zip").prefix(4)))
        #expect(!MediaBackup.isArchive(startingWith: Data("{ \"f".utf8)))
        #expect(!MediaBackup.isArchive(startingWith: Data()))
    }

    @Test("the version matches spec/media-backup.schema.json")
    func versionMatchesSchema() throws {
        struct Schema: Decodable {
            struct Properties: Decodable {
                struct Constant: Decodable { let const: Int }
                let formatVersion: Constant
            }
            let properties: Properties
        }
        let schema = try JSONDecoder().decode(
            Schema.self,
            from: exampleArchive("../media-backup.schema.json")
        )

        #expect(schema.properties.formatVersion.const == MediaBackup.currentVersion)
    }
}
