/// Attachments while a variant is edited. Files are only deleted once the edit is saved or discarded.
struct AttachmentDraft: Equatable {
    private let saved: [String]
    private(set) var current: [String]
    private var added: [String] = []

    init(saved: [String] = []) {
        self.saved = saved
        current = saved
    }

    var hasChanges: Bool { current != saved }

    var obsoleteAfterSaving: [String] { (saved + added).filter { !current.contains($0) } }

    var obsoleteAfterDiscarding: [String] { added }

    mutating func add(_ filename: String) {
        current.append(filename)
        added.append(filename)
    }

    mutating func remove(_ filename: String) {
        current.removeAll { $0 == filename }
    }
}
