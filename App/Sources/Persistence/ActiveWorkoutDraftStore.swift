import Foundation

/// Atomic on-device JSON store preserving an in-progress workout draft across app termination.
struct ActiveWorkoutDraftStore: Sendable {
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base =
                (try? FileManager.default.url(
                    for: .applicationSupportDirectory,
                    in: .userDomainMask,
                    appropriateFor: nil,
                    create: true
                )) ?? FileManager.default.temporaryDirectory
            self.fileURL = base.appendingPathComponent("active-workout-draft.json")
        }
    }

    func save(_ draft: ActiveWorkoutDraft) {
        let dir = fileURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(draft) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    func load() -> ActiveWorkoutDraft? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let draft = try? decoder.decode(ActiveWorkoutDraft.self, from: data),
            draft.version == ActiveWorkoutDraft.currentVersion
        else { return nil }
        return draft
    }

    func clear() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Keeps the draft under another name, so that it is not restored into data it does not belong to.
    func setAside(at date: Date) {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try? FileManager.default.moveItem(
            at: fileURL,
            to: StoreFiles.asideURL(for: fileURL, at: date)
        )
    }
}
