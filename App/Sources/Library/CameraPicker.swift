import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// The camera of the system for photos and videos. The result is stored with the media of the variants.
struct CameraPicker: UIViewControllerRepresentable {
    /// Receives the name of the stored file.
    let onFinish: (Result<String, any Error>) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    /// Asks for the permission on first use. Without it the camera would only show a black picture.
    static func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.mediaTypes = [UTType.image.identifier, UTType.movie.identifier]
        controller.videoQuality = .typeHigh
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate,
        UINavigationControllerDelegate
    {
        private let picker: CameraPicker

        init(_ picker: CameraPicker) {
            self.picker = picker
        }

        func imagePickerController(
            _ controller: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            picker.onFinish(Result { try Self.store(info) })
            picker.dismiss()
        }

        func imagePickerControllerDidCancel(_ controller: UIImagePickerController) {
            picker.dismiss()
        }

        private static func store(
            _ info: [UIImagePickerController.InfoKey: Any]
        ) throws -> String {
            if let video = info[.mediaURL] as? URL {
                return try LocalMediaStorage.save(contentsOf: video)
            }
            guard
                let photo = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9)
            else { throw CocoaError(.fileReadCorruptFile) }
            return try LocalMediaStorage.save(data: photo, fileExtension: "jpg")
        }
    }
}
