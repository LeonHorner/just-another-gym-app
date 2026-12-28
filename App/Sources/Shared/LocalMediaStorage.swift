import Foundation
import GymCore

/// Stores and loads user-selected exercise photos/videos strictly on-device under Application Support.
enum LocalMediaStorage {
    private static func mediaDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = base.appendingPathComponent("VariantMedia", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func save(data: Data, fileExtension: String) throws -> String {
        let filename = newFilename(fileExtension: fileExtension)
        let url = try mediaDirectory().appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        return filename
    }

    /// Copies a file without loading it into memory, because a video can be large.
    static func save(contentsOf source: URL) throws -> String {
        let filename = newFilename(fileExtension: source.pathExtension)
        let target = try mediaDirectory().appendingPathComponent(filename)
        try FileManager.default.copyItem(at: source, to: target)
        return filename
    }

    private static func newFilename(fileExtension: String) -> String {
        let ext = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        return "\(UUID().uuidString).\(ext.isEmpty ? "jpg" : ext)"
    }

    /// Name of an imported file. It keeps the id, so that another import recognizes the file.
    static func filename(for file: MediaBackupFile) -> String {
        "\(file.id.uuidString).\(file.fileExtension)"
    }

    /// Moves an imported file from `directory` to the other media. Returns its name, or nil when that failed.
    static func adopt(_ file: MediaBackupFile, from directory: URL) -> String? {
        let filename = filename(for: file)
        guard let target = try? mediaDirectory().appendingPathComponent(filename) else {
            return nil
        }
        if FileManager.default.fileExists(atPath: target.path) { return filename }
        do {
            try FileManager.default.moveItem(
                at: directory.appendingPathComponent(filename),
                to: target
            )
            return filename
        } catch {
            return nil
        }
    }

    static func url(for filename: String) -> URL? {
        guard let dir = try? mediaDirectory() else { return nil }
        let fileURL = dir.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL : nil
    }

    static func delete(filename: String) {
        guard let url = url(for: filename) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func deleteAll() {
        guard let dir = try? mediaDirectory() else { return }
        if let contents = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil
        ) {
            for item in contents {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }
}
