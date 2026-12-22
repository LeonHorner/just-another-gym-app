import Foundation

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
        let ext = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let filename = "\(UUID().uuidString).\(ext.isEmpty ? "jpg" : ext)"
        let url = try mediaDirectory().appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        return filename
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
        if let contents = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in contents {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }
}
