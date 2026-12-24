import Foundation

/// The files in which SwiftData keeps a store: the database and the two files that SQLite writes next to it.
struct StoreFiles {
    /// The database file. The other files have its name with an ending.
    let database: URL

    private static let endings = ["", "-wal", "-shm"]

    private static func file(_ ending: String, of database: URL) -> URL {
        URL(fileURLWithPath: database.path + ending)
    }

    /// Renames the files, so that the app no longer finds the store. Nothing is deleted, because a later
    /// version of the app may be able to read the data. Either every file is renamed or none.
    func setAside(at date: Date) throws {
        let fileManager = FileManager.default
        let aside = Self.asideURL(for: database, at: date)
        var renamed: [(from: URL, to: URL)] = []
        do {
            for ending in Self.endings {
                let source = Self.file(ending, of: database)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                let target = Self.file(ending, of: aside)
                try fileManager.moveItem(at: source, to: target)
                renamed.append((from: source, to: target))
            }
        } catch {
            for step in renamed.reversed() {
                try? fileManager.moveItem(at: step.to, to: step.from)
            }
            throw error
        }
    }

    /// The name under which `file` is set aside: "default.store" becomes "default.unreadable-1800000000.store".
    static func asideURL(for file: URL, at date: Date) -> URL {
        let name = file.deletingPathExtension().lastPathComponent
        return file.deletingLastPathComponent()
            .appendingPathComponent("\(name).unreadable-\(Int(date.timeIntervalSince1970))")
            .appendingPathExtension(file.pathExtension)
    }

    /// Copies the files into `directory` under `name`, followed by the ending of each file, and returns the
    /// copies. The folder is emptied first, so that it only holds these copies.
    func copies(in directory: URL, named name: String) throws -> [URL] {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent(name)
        var copied: [URL] = []
        for ending in Self.endings {
            let source = Self.file(ending, of: database)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let target = Self.file(ending, of: copy)
            try fileManager.copyItem(at: source, to: target)
            copied.append(target)
        }
        return copied
    }
}
