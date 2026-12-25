import Foundation
import Testing

@testable import JustAnotherGymApp

@Suite("Files of the store")
struct StoreFilesTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let directory = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString
    )
    private let database = Data("database".utf8)
    private let writeAheadLog = Data("changes that are not in the database yet".utf8)

    private var databaseURL: URL { directory.appending(path: "test.store") }
    private var writeAheadLogURL: URL { directory.appending(path: "test.store-wal") }
    private var asideURL: URL { directory.appending(path: "test.unreadable-1800000000.store") }
    private var asideWriteAheadLogURL: URL {
        directory.appending(path: "test.unreadable-1800000000.store-wal")
    }

    /// A database with a write-ahead log and without the third file, which SQLite only keeps while it is open.
    private func makeFiles() throws -> StoreFiles {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try database.write(to: databaseURL)
        try writeAheadLog.write(to: writeAheadLogURL)
        return StoreFiles(database: databaseURL)
    }

    private func content(of url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    @Test("a file is set aside under its name with a mark and the time")
    func nameOfFileSetAside() {
        let file = URL(fileURLWithPath: "/data/default.store")

        let aside = StoreFiles.asideURL(for: file, at: date)

        #expect(aside.path == "/data/default.unreadable-1800000000.store")
    }

    @Test("setting aside renames the database and the file next to it without changing them")
    func setsEveryFileAside() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try makeFiles()

        try files.setAside(at: date)

        #expect(content(of: asideURL) == database)
        #expect(content(of: asideWriteAheadLogURL) == writeAheadLog)
        #expect(content(of: databaseURL) == nil)
        #expect(content(of: writeAheadLogURL) == nil)
    }

    @Test("setting aside changes nothing when one of the files cannot be renamed")
    func setsNoFileAsideWhenOneFails() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try makeFiles()
        let inTheWay = Data("already there".utf8)
        try inTheWay.write(to: asideWriteAheadLogURL)

        #expect(throws: (any Error).self) {
            try files.setAside(at: date)
        }

        #expect(content(of: databaseURL) == database)
        #expect(content(of: writeAheadLogURL) == writeAheadLog)
        #expect(content(of: asideURL) == nil)
        #expect(content(of: asideWriteAheadLogURL) == inTheWay)
    }

    @Test("the copies hold every file under the given name and leave the files as they are")
    func copiesEveryFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try makeFiles()
        let copyDirectory = directory.appending(path: "copies")

        let copies = try files.copies(in: copyDirectory, named: "copy.store")

        #expect(copies.map(\.lastPathComponent) == ["copy.store", "copy.store-wal"])
        #expect(content(of: copyDirectory.appending(path: "copy.store")) == database)
        #expect(content(of: copyDirectory.appending(path: "copy.store-wal")) == writeAheadLog)
        #expect(content(of: databaseURL) == database)
        #expect(content(of: writeAheadLogURL) == writeAheadLog)
    }

    @Test("copying again replaces the earlier copies")
    func copiesReplaceEarlierCopies() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try makeFiles()
        let copyDirectory = directory.appending(path: "copies")
        _ = try files.copies(in: copyDirectory, named: "copy.store")
        try FileManager.default.removeItem(at: writeAheadLogURL)

        let copies = try files.copies(in: copyDirectory, named: "copy.store")

        #expect(copies.map(\.lastPathComponent) == ["copy.store"])
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: copyDirectory.path) == [
                "copy.store"
            ]
        )
    }
}
