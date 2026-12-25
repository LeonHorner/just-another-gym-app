import Foundation

/// Errors raised when reading or writing a ZIP archive.
public enum ZipArchiveError: Error, Sendable, Equatable {
    /// The file is no ZIP archive, or its end is missing.
    case notAnArchive
    /// The content contradicts itself or a checksum does not match.
    case damaged
    /// A valid archive that uses compression, encryption, several parts or ZIP64.
    case unsupported
    /// The archive would need more than 4 GB or more than 65,534 files.
    case tooLarge
    /// A file changed while it was added.
    case contentChanged
}

/// Returns the next part of a file, or nil at its end.
public typealias ChunkReader = () throws -> Data?

/// Checksum that ZIP stores for every file.
struct CRC32 {
    private static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in
            value & 1 == 1 ? (value >> 1) ^ 0xEDB8_8320 : value >> 1
        }
    }

    private var state: UInt32 = 0xFFFF_FFFF

    var value: UInt32 { ~state }

    mutating func update(_ data: Data) {
        var current = state
        let table = Self.table
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for byte in bytes {
                current = table[Int((current ^ UInt32(byte)) & 0xFF)] ^ (current >> 8)
            }
        }
        state = current
    }
}

private enum ZipSignature {
    static let localHeader: UInt32 = 0x0403_4B50
    static let centralHeader: UInt32 = 0x0201_4B50
    static let end: UInt32 = 0x0605_4B50
}

/// Writes a ZIP archive part by part, so that no file has to fit into memory. The files are stored without
/// compression, because photos and videos are already compressed.
public struct ZipArchiveWriter {
    private struct Entry {
        let name: Data
        let size: UInt32
        let checksum: UInt32
        let offset: UInt32
    }

    private static let limit = UInt64(UInt32.max)
    private static let maximumEntryCount = 65_534

    private let write: (Data) throws -> Void
    private var entries: [Entry] = []
    private var offset: UInt64 = 0

    public init(write: @escaping (Data) throws -> Void) {
        self.write = write
    }

    /// Adds a file. Its size and checksum come before its content in the archive, so `open` is called twice.
    public mutating func add(name: String, open: () throws -> ChunkReader) throws {
        let measured = try Self.read(open()) { _ in }
        let nameData = Data(name.utf8)
        guard nameData.count <= Int(UInt16.max),
            entries.count < Self.maximumEntryCount,
            offset + 30 + UInt64(nameData.count) + measured.size < Self.limit
        else { throw ZipArchiveError.tooLarge }

        let entry = Entry(
            name: nameData,
            size: UInt32(measured.size),
            checksum: measured.checksum,
            offset: UInt32(offset)
        )
        var header = Data()
        header.append(littleEndian: ZipSignature.localHeader)
        header.append(Self.commonFields(of: entry))
        header.append(nameData)
        try write(header)
        let written = try Self.read(open()) { try self.write($0) }
        guard written == measured else { throw ZipArchiveError.contentChanged }

        offset += UInt64(header.count) + measured.size
        entries.append(entry)
    }

    /// Writes the list of files. The archive is complete afterwards.
    public mutating func finish() throws {
        var directory = Data()
        for entry in entries {
            directory.append(littleEndian: ZipSignature.centralHeader)
            directory.append(littleEndian: UInt16(20))
            directory.append(Self.commonFields(of: entry))
            // Comment length, disk number, internal and external attributes.
            directory.append(Data(count: 10))
            directory.append(littleEndian: entry.offset)
            directory.append(entry.name)
        }
        guard offset + UInt64(directory.count) < Self.limit else { throw ZipArchiveError.tooLarge }

        var end = Data()
        end.append(littleEndian: ZipSignature.end)
        end.append(Data(count: 4))
        end.append(littleEndian: UInt16(entries.count))
        end.append(littleEndian: UInt16(entries.count))
        end.append(littleEndian: UInt32(directory.count))
        end.append(littleEndian: UInt32(offset))
        end.append(Data(count: 2))
        try write(directory)
        try write(end)
    }

    /// The fields that the header of a file and the list of files share, from the version to the extra length.
    private static func commonFields(of entry: Entry) -> Data {
        // Marks a name as UTF-8 when it needs more than ASCII.
        let flags: UInt16 = entry.name.allSatisfy { $0 < 0x80 } ? 0 : 0x0800
        var fields = Data()
        fields.append(littleEndian: UInt16(20))
        fields.append(littleEndian: flags)
        fields.append(littleEndian: UInt16(0))
        // Always 1980-01-01, the first date of the format: the time of the export is in the backup itself.
        fields.append(littleEndian: UInt16(0))
        fields.append(littleEndian: UInt16(0x0021))
        fields.append(littleEndian: entry.checksum)
        fields.append(littleEndian: entry.size)
        fields.append(littleEndian: entry.size)
        fields.append(littleEndian: UInt16(entry.name.count))
        fields.append(littleEndian: UInt16(0))
        return fields
    }

    private struct Measurement: Equatable {
        var size: UInt64
        var checksum: UInt32
    }

    private static func read(_ next: ChunkReader, body: (Data) throws -> Void) throws -> Measurement
    {
        var size: UInt64 = 0
        var checksum = CRC32()
        while let chunk = try next(), !chunk.isEmpty {
            size += UInt64(chunk.count)
            checksum.update(chunk)
            try body(chunk)
        }
        return Measurement(size: size, checksum: checksum.value)
    }
}

/// Reads a ZIP archive with files that are stored without compression. Everything the archive states is checked
/// against its real size, so a damaged or forged file cannot unpack to more than it holds.
public struct ZipArchiveReader {
    public struct Entry: Sendable, Equatable {
        public let name: String
        public let size: Int
        let checksum: UInt32
        let headerOffset: Int
    }

    private static let endLength = 22
    private static let maximumDirectorySize = 32 * 1024 * 1024

    public let entries: [Entry]
    private let directoryOffset: Int
    private let read: (_ offset: Int, _ count: Int) throws -> Data

    /// `size` is the size of the archive. `read` returns `count` bytes from `offset`.
    public init(size: Int, read: @escaping (_ offset: Int, _ count: Int) throws -> Data) throws {
        self.read = read
        guard size >= Self.endLength else { throw ZipArchiveError.notAnArchive }
        let tailLength = min(size, Self.endLength + Int(UInt16.max))
        let tailOffset = size - tailLength
        let tail = try Self.bytes(read(tailOffset, tailLength), count: tailLength)
        guard let end = Self.endRecord(in: tail) else { throw ZipArchiveError.notAnArchive }

        let count = Int(tail.uint16(at: end + 10))
        let directorySize = Int(tail.uint32(at: end + 12))
        let directoryOffset = Int(tail.uint32(at: end + 16))
        guard tail.uint16(at: end + 4) == 0, tail.uint16(at: end + 6) == 0,
            Int(tail.uint16(at: end + 8)) == count,
            count != Int(UInt16.max), directoryOffset != Int(UInt32.max),
            directorySize <= Self.maximumDirectorySize
        else { throw ZipArchiveError.unsupported }
        guard directoryOffset + directorySize <= tailOffset + end else {
            throw ZipArchiveError.damaged
        }

        let directory = try Self.bytes(read(directoryOffset, directorySize), count: directorySize)
        self.directoryOffset = directoryOffset
        entries = try Self.parse(directory, count: count, directoryOffset: directoryOffset)
    }

    /// An archive that is already in memory.
    public init(data: Data) throws {
        let bytes = [UInt8](data)
        try self.init(size: bytes.count) { offset, count in
            Data(bytes[offset..<(offset + count)])
        }
    }

    /// Hands over the content of `entry` part by part. Throws after the last part when the checksum is wrong, so
    /// the content must not be used before this returns.
    public func forEachChunk(
        of entry: Entry,
        maximumSize: Int = 1 << 20,
        body: (Data) throws -> Void
    ) throws {
        let header = try Self.bytes(read(entry.headerOffset, 30), count: 30)
        guard header.uint32(at: 0) == ZipSignature.localHeader else {
            throw ZipArchiveError.damaged
        }
        var offset =
            entry.headerOffset + 30 + Int(header.uint16(at: 26)) + Int(header.uint16(at: 28))
        guard offset + entry.size <= directoryOffset else { throw ZipArchiveError.damaged }

        var remaining = entry.size
        var checksum = CRC32()
        while remaining > 0 {
            let count = min(remaining, maximumSize)
            let chunk = try read(offset, count)
            guard chunk.count == count else { throw ZipArchiveError.damaged }
            checksum.update(chunk)
            try body(chunk)
            offset += count
            remaining -= count
        }
        guard checksum.value == entry.checksum else { throw ZipArchiveError.damaged }
    }

    /// The whole content of `entry`, for small files.
    public func data(of entry: Entry, maximumSize: Int) throws -> Data {
        guard entry.size <= maximumSize else { throw ZipArchiveError.tooLarge }
        var result = Data()
        try forEachChunk(of: entry) { result.append($0) }
        return result
    }

    private static func bytes(_ data: Data, count: Int) throws -> [UInt8] {
        guard data.count == count else { throw ZipArchiveError.damaged }
        return [UInt8](data)
    }

    /// The position of the end record: the last one whose comment ends with the file.
    private static func endRecord(in tail: [UInt8]) -> Int? {
        stride(from: tail.count - endLength, through: 0, by: -1).first { position in
            tail.uint32(at: position) == ZipSignature.end
                && position + endLength + Int(tail.uint16(at: position + 20)) == tail.count
        }
    }

    private static func parse(_ directory: [UInt8], count: Int, directoryOffset: Int) throws
        -> [Entry]
    {
        var entries: [Entry] = []
        var names = Set<String>()
        var position = 0
        for _ in 0..<count {
            guard position + 46 <= directory.count,
                directory.uint32(at: position) == ZipSignature.centralHeader
            else {
                throw ZipArchiveError.damaged
            }
            let isEncrypted = directory.uint16(at: position + 8) & 1 == 1
            let method = directory.uint16(at: position + 10)
            let storedSize = directory.uint32(at: position + 20)
            let size = directory.uint32(at: position + 24)
            let nameLength = Int(directory.uint16(at: position + 28))
            let headerOffset = directory.uint32(at: position + 42)
            guard !isEncrypted, method == 0, size != UInt32.max, headerOffset != UInt32.max else {
                throw ZipArchiveError.unsupported
            }
            let nameStart = position + 46
            guard storedSize == size, nameStart + nameLength <= directory.count,
                let name = String(
                    bytes: directory[nameStart..<(nameStart + nameLength)],
                    encoding: .utf8
                ),
                names.insert(name).inserted
            else { throw ZipArchiveError.damaged }
            entries.append(
                Entry(
                    name: name,
                    size: Int(size),
                    checksum: directory.uint32(at: position + 16),
                    headerOffset: Int(headerOffset)
                )
            )
            position =
                nameStart + nameLength + Int(directory.uint16(at: position + 30))
                + Int(directory.uint16(at: position + 32))
        }
        // Files that share bytes would unpack to more than the archive holds.
        var nextOffset = directoryOffset
        for entry in entries.sorted(by: { $0.headerOffset > $1.headerOffset }) {
            guard entry.headerOffset + 30 + entry.name.utf8.count + entry.size <= nextOffset else {
                throw ZipArchiveError.damaged
            }
            nextOffset = entry.headerOffset
        }
        return entries
    }
}

extension Data {
    fileprivate mutating func append(littleEndian value: UInt16) {
        append(UInt8(truncatingIfNeeded: value))
        append(UInt8(truncatingIfNeeded: value >> 8))
    }

    fileprivate mutating func append(littleEndian value: UInt32) {
        append(littleEndian: UInt16(truncatingIfNeeded: value))
        append(littleEndian: UInt16(truncatingIfNeeded: value >> 16))
    }
}

extension [UInt8] {
    fileprivate func uint16(at position: Int) -> UInt16 {
        UInt16(self[position]) | UInt16(self[position + 1]) << 8
    }

    fileprivate func uint32(at position: Int) -> UInt32 {
        UInt32(uint16(at: position)) | UInt32(uint16(at: position + 2)) << 16
    }
}
