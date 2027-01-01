import Foundation
import GymCore

/// Problems with a backup with photos and videos, in the language of the app.
enum MediaBackupProblem {
    static func message(for error: any Error) -> String {
        switch error {
        case ZipArchiveError.tooLarge:
            String(
                appLocalized:
                    "The backup would be larger than 4 GB. Reduce the videos and try again."
            )
        case ZipArchiveError.unsupported:
            String(
                appLocalized:
                    "This ZIP file is compressed or uses another variant of the format. Import the file as the app created it."
            )
        case ZipArchiveError.notAnArchive, ZipArchiveError.damaged, MediaBackupError.incomplete:
            String(appLocalized: "The backup is damaged or incomplete. Nothing was imported.")
        case MediaBackupError.unsupportedVersion:
            String(
                appLocalized:
                    "The backup was made by a newer version of the app. Update the app and try again."
            )
        default:
            error.localizedDescription
        }
    }
}

/// A photo or video on the device, with the variant it belongs to.
struct StoredMediaFile: Equatable, Sendable {
    let variantId: UUID
    let url: URL
    /// Set for the main image of the variant.
    var mainImage: ImageCrop?
}

/// Creates and reads backups with photos and videos. Files are handled part by part, because videos can be larger
/// than the memory.
enum MediaBackupArchive {
    private static let chunkSize = 1 << 20

    static var exportDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "media-backup",
            isDirectory: true
        )
    }

    static var unpackDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "media-import",
            isDirectory: true
        )
    }

    static func discardUnpackedFiles() {
        try? FileManager.default.removeItem(at: unpackDirectory)
    }

    static func fileName(at date: Date, timeZone: TimeZone = .current) -> String {
        BackupFile.name(at: date, timeZone: timeZone)
            .replacingOccurrences(of: "-backup-", with: "-backup-media-")
            .replacingOccurrences(of: ".json", with: ".zip")
    }

    /// Writes `fileName` into `directory`, which is emptied first. `progress` receives the finished share of the
    /// files. When this throws or is canceled, the directory is gone again.
    static func create(
        document: Data,
        media: [StoredMediaFile],
        options: MediaBackupOptions,
        in directory: URL,
        fileName: String,
        progress: @MainActor @Sendable (Double) -> Void = { _ in }
    ) async throws -> URL {
        let fileManager = FileManager.default
        let copies = directory.appendingPathComponent("copies", isDirectory: true)
        try? fileManager.removeItem(at: directory)
        do {
            try fileManager.createDirectory(at: copies, withIntermediateDirectories: true)
            var sources: [UUID: URL] = [:]
            var files: [MediaBackupFile] = []
            for (index, item) in media.enumerated() {
                try Task.checkCancellation()
                let copy = try await MediaConverter.copy(of: item.url, options: options, in: copies)
                let source = copy ?? item.url
                let id = MediaBackupFile.id(ofStoredFile: item.url.lastPathComponent) ?? UUID()
                if let file = MediaBackupFile(
                    id: id,
                    variantId: item.variantId,
                    fileExtension: source.pathExtension,
                    mainImage: item.mainImage
                ) {
                    sources[id] = source
                    files.append(file)
                }
                await progress(Double(index + 1) / Double(media.count))
            }

            let target = directory.appendingPathComponent(fileName)
            guard fileManager.createFile(atPath: target.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            try MediaBackup.write(
                document: document,
                files: files,
                open: { file in
                    guard let source = sources[file.id] else { throw CocoaError(.fileNoSuchFile) }
                    let input = try FileHandle(forReadingFrom: source)
                    return {
                        try Task.checkCancellation()
                        return try autoreleasepool { try input.read(upToCount: chunkSize) }
                    }
                },
                to: { try output.write(contentsOf: $0) }
            )
            try fileManager.removeItem(at: copies)
            return target
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }

    /// Whether the file at `url` is an archive and not a JSON backup.
    static func isArchive(_ url: URL) throws -> Bool {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        return MediaBackup.isArchive(startingWith: try input.read(upToCount: 4) ?? Data())
    }

    /// Unpacks the media that is not on the device yet into `directory` and checks every file. Nothing in the app
    /// changes until the result is imported.
    static func unpack(_ url: URL, existingIds: Set<UUID>, into directory: URL) async throws
        -> UnpackedMediaBackup
    {
        let fileManager = FileManager.default
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        let size = Int(try input.seekToEnd())
        let archive = try ZipArchiveReader(size: size) { offset, count in
            try input.seek(toOffset: UInt64(offset))
            return try input.read(upToCount: count) ?? Data()
        }
        let backup = try MediaBackup(archive: archive)
        let variantIds = Set(backup.files.map(\.variantId))
        let files = backup.filesToAdd(existingIds: existingIds, variantIds: variantIds)
        try? fileManager.removeItem(at: directory)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            for file in files {
                let target = directory.appendingPathComponent(LocalMediaStorage.filename(for: file))
                guard fileManager.createFile(atPath: target.path, contents: nil) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let output = try FileHandle(forWritingTo: target)
                defer { try? output.close() }
                try backup.forEachChunk(of: file) { chunk in
                    try Task.checkCancellation()
                    try output.write(contentsOf: chunk)
                }
            }
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
        return UnpackedMediaBackup(
            document: backup.document,
            files: files,
            skippedCount: backup.files.count - files.count,
            directory: directory
        )
    }
}

/// The checked content of a backup with photos and videos that waits for the confirmation of the user.
struct UnpackedMediaBackup: Sendable {
    let document: Data
    /// The files in `directory`, which are new on this device.
    let files: [MediaBackupFile]
    /// Files that are on the device already.
    let skippedCount: Int
    let directory: URL
}
