import AVFoundation

/// An audio file of the user as the sound of the rest notification.
struct CustomRestSound: Equatable, Sendable {
    /// Name of the converted copy in `directory`.
    var fileName: String
    /// Name of the chosen file, without its extension.
    var title: String

    /// Where iOS looks for notification sounds that are not part of the app.
    static let directory = URL.libraryDirectory.appending(
        path: "Sounds",
        directoryHint: .isDirectory
    )

    /// iOS plays its default sound instead of a file of 30 seconds or more.
    static let maximumSeconds = 29.0

    enum ImportError: Error {
        case empty
    }

    /// Converts the start of an audio file to a format that iOS accepts for notifications. An earlier copy is
    /// removed once the new one is complete.
    static func importing(_ url: URL, into directory: URL = directory) throws -> CustomRestSound {
        let needsStop = url.startAccessingSecurityScopedResource()
        defer { if needsStop { url.stopAccessingSecurityScopedResource() } }

        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        // A new name, because iOS can keep playing the content it knows by an old one.
        let copy = directory.appending(path: "rest_custom_\(UUID().uuidString).caf")
        do {
            try convert(url, to: copy)
        } catch {
            try? files.removeItem(at: copy)
            throw error
        }
        for file in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where file.lastPathComponent != copy.lastPathComponent {
            try? files.removeItem(at: file)
        }
        return CustomRestSound(
            fileName: copy.lastPathComponent,
            title: url.deletingPathExtension().lastPathComponent
        )
    }

    private static func convert(_ source: URL, to target: URL) throws {
        let input = try AVAudioFile(forReading: source)
        let format = input.processingFormat
        let output = try AVAudioFile(
            forWriting: target,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
        )
        defer { output.close() }

        let frames = min(input.length, AVAudioFramePosition(maximumSeconds * format.sampleRate))
        guard frames > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768)
        else { throw ImportError.empty }
        while output.length < frames {
            let count = min(frames - output.length, AVAudioFramePosition(buffer.frameCapacity))
            try input.read(into: buffer, frameCount: AVAudioFrameCount(count))
            // The length of a compressed file is an estimate, so it can end earlier.
            guard buffer.frameLength > 0 else { break }
            try output.write(from: buffer)
        }
        guard output.length > 0 else { throw ImportError.empty }
    }
}
