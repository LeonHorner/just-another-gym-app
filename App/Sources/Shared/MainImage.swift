import GymCore

/// The photo that stands for a variant, with the part of it that is shown.
struct MainImage: Equatable, Sendable {
    var filename: String
    var crop = ImageCrop()
}
