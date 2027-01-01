import GymCore

/// Attachments while a variant is edited. Files are only deleted once the edit is saved or discarded.
struct AttachmentDraft: Equatable {
    private let saved: [String]
    private(set) var current: [String]
    private(set) var mainImage: MainImage?
    private let savedMainImage: MainImage?
    private var added: [String] = []

    init(saved: [String] = [], mainImage: MainImage? = nil) {
        self.saved = saved
        self.mainImage = mainImage
        savedMainImage = mainImage
        current = saved
    }

    var hasChanges: Bool { current != saved || mainImage != savedMainImage }

    var obsoleteAfterSaving: [String] { (saved + added).filter { !current.contains($0) } }

    var obsoleteAfterDiscarding: [String] { added }

    mutating func add(_ filename: String) {
        current.append(filename)
        added.append(filename)
    }

    mutating func remove(_ filename: String) {
        current.removeAll { $0 == filename }
        if mainImage?.filename == filename { mainImage = nil }
    }

    /// Makes the photo the main image, or leaves the variant without one if it was.
    mutating func toggleMainImage(_ filename: String) {
        mainImage = mainImage?.filename == filename ? nil : MainImage(filename: filename)
    }

    mutating func cropMainImage(_ crop: ImageCrop) {
        mainImage?.crop = crop
    }
}
