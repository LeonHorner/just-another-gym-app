import Foundation

/// Errors raised for an archive that is no complete backup with photos and videos.
public enum MediaBackupError: Error, Sendable, Equatable {
    /// The archive does not hold the backup, the list of media or a file from that list.
    case incomplete
    case unsupportedVersion(Int)
}

/// A photo or video of a variant, as listed in `media.json`.
public struct MediaBackupFile: Codable, Sendable, Equatable, Identifiable {
    /// Stays the same when the file is exported in another format, so an import recognizes it.
    public let id: UUID
    public let variantId: UUID
    /// Lower case and without a dot.
    public let fileExtension: String
    /// Set for the main image of the variant, with the part of it that is shown.
    public let mainImage: ImageCrop?

    /// Returns nil when the extension could not be part of a file name on every device.
    public init?(id: UUID, variantId: UUID, fileExtension: String, mainImage: ImageCrop? = nil) {
        let fileExtension = fileExtension.lowercased()
        guard Self.isValid(fileExtension) else { return nil }
        self.id = id
        self.variantId = variantId
        self.fileExtension = fileExtension
        self.mainImage = mainImage
    }

    /// Place of the file in the archive. It follows from the id, so an archive cannot name another place.
    public var path: String {
        "media/\(id.uuidString.lowercased()).\(fileExtension)"
    }

    static func isValid(_ fileExtension: String) -> Bool {
        (1...10).contains(fileExtension.utf8.count)
            && fileExtension.utf8.allSatisfy {
                (0x61...0x7A).contains($0) || (0x30...0x39).contains($0)
            }
    }

    /// The id of a file that the app stored, which names its files "<id>.<extension>".
    public static func id(ofStoredFile name: String) -> UUID? {
        name.split(separator: ".", omittingEmptySubsequences: false).first.flatMap {
            UUID(uuidString: String($0))
        }
    }
}

/// A backup with photos and videos: a ZIP archive with the backup, the list of media and the media files, as
/// described in `spec/media-backup.schema.json`.
public struct MediaBackup {
    public static let currentVersion = 1
    static let documentName = "backup.json"
    static let manifestName = "media.json"
    private static let maximumDocumentSize = 256 * 1024 * 1024
    private static let maximumManifestSize = 32 * 1024 * 1024

    private struct Manifest: Codable {
        var formatVersion: Int
        var files: [MediaBackupFile]
    }

    private struct VersionProbe: Decodable {
        let formatVersion: Int
    }

    /// The backup as defined by `spec/export.schema.json`.
    public let document: Data
    public let files: [MediaBackupFile]
    private let archive: ZipArchiveReader
    private let entries: [UUID: ZipArchiveReader.Entry]

    /// Whether a file that starts with `prefix` is an archive and not a JSON backup.
    public static func isArchive(startingWith prefix: Data) -> Bool {
        prefix.starts(with: [0x50, 0x4B])
    }

    /// Writes a backup part by part. `open` starts reading a file and is called twice for each one.
    public static func write(
        document: Data,
        files: [MediaBackupFile],
        open: (MediaBackupFile) throws -> ChunkReader,
        to write: @escaping (Data) throws -> Void
    ) throws {
        let files = files.keepingFirstOfEachId()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifest = try encoder.encode(Manifest(formatVersion: currentVersion, files: files))
        var archive = ZipArchiveWriter(write: write)
        try archive.add(name: documentName) { singleChunk(document) }
        try archive.add(name: manifestName) { singleChunk(manifest) }
        for file in files {
            try archive.add(name: file.path) { try open(file) }
        }
        try archive.finish()
    }

    /// Reads the backup and the list of media. The media files are checked when they are read.
    public init(archive: ZipArchiveReader) throws {
        let byName = Dictionary(
            archive.entries.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let documentEntry = byName[Self.documentName],
            let manifestEntry = byName[Self.manifestName]
        else {
            throw MediaBackupError.incomplete
        }
        let manifestData = try archive.data(
            of: manifestEntry,
            maximumSize: Self.maximumManifestSize
        )
        guard
            let version = try? JSONDecoder().decode(VersionProbe.self, from: manifestData)
                .formatVersion
        else {
            throw MediaBackupError.incomplete
        }
        guard version == Self.currentVersion else {
            throw MediaBackupError.unsupportedVersion(version)
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData),
            manifest.files.allSatisfy({ MediaBackupFile.isValid($0.fileExtension) })
        else { throw MediaBackupError.incomplete }

        var entries: [UUID: ZipArchiveReader.Entry] = [:]
        var files: [MediaBackupFile] = []
        for file in manifest.files where entries[file.id] == nil {
            guard let entry = byName[file.path] else { throw MediaBackupError.incomplete }
            entries[file.id] = entry
            files.append(file)
        }
        document = try archive.data(of: documentEntry, maximumSize: Self.maximumDocumentSize)
        self.files = files
        self.archive = archive
        self.entries = entries
    }

    /// Size of a media file in bytes.
    public func size(of file: MediaBackupFile) -> Int {
        entries[file.id]?.size ?? 0
    }

    /// Hands over the content of a media file part by part. The content must not be used before this returns,
    /// because its checksum is checked at the end.
    public func forEachChunk(of file: MediaBackupFile, body: (Data) throws -> Void) throws {
        guard let entry = entries[file.id] else { throw MediaBackupError.incomplete }
        try archive.forEachChunk(of: entry, body: body)
    }

    /// The files that an import adds: those of a variant in `variantIds` whose id is not on the device yet.
    public func filesToAdd(existingIds: Set<UUID>, variantIds: Set<UUID>) -> [MediaBackupFile] {
        files.filter { !existingIds.contains($0.id) && variantIds.contains($0.variantId) }
    }

    private static func singleChunk(_ data: Data) -> ChunkReader {
        var next: Data? = data
        return {
            defer { next = nil }
            return next
        }
    }
}
