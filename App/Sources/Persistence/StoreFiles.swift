import Foundation

/// The files in which SwiftData keeps a store: the database and the two files that SQLite writes next to it.
struct StoreFiles {
    /// The database file. The other files have its name with an ending.
    let database: URL

    /// Renames the files, so that the app no longer finds the store.
    func setAside(at date: Date) throws {}

    /// The name under which `file` is set aside.
    static func asideURL(for file: URL, at date: Date) -> URL {
        file
    }

    /// Copies the files into `directory` under `name` and returns the copies.
    func copies(in directory: URL, named name: String) throws -> [URL] {
        []
    }
}
