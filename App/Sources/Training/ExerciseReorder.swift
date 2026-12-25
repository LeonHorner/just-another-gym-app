import SwiftUI
import UIKit

/// Live state while an exercise pill is dragged to a new position in the exercise strip.
struct ExerciseReorderDrag: Equatable {
    let exerciseId: UUID
    let sourceIndex: Int
    let startX: CGFloat
    var translation: CGFloat = 0
    var targetIndex: Int
}

/// Geometry of the live preview: which slot the dragged pill takes and how far the others move aside.
enum ExerciseReorderLayout {
    static let spacing: CGFloat = 8

    /// The dragged pill takes the slot of the farthest pill whose center its leading edge has passed.
    static func targetIndex(source: Int, translation: CGFloat, frames: [CGRect]) -> Int {
        guard frames.indices.contains(source) else { return source }
        let dragged = frames[source]
        if translation > 0 {
            return frames.indices.last {
                $0 > source && dragged.maxX + translation > frames[$0].midX
            } ?? source
        }
        return frames.indices.first { $0 < source && dragged.minX + translation < frames[$0].midX }
            ?? source
    }

    /// Horizontal offset of the pill at `index` while the pill at `source` hovers over the slot `target`.
    static func displacement(of index: Int, source: Int, target: Int, draggedWidth: CGFloat)
        -> CGFloat
    {
        if index > source && index <= target {
            return -(draggedWidth + spacing)
        }
        if index < source && index >= target {
            return draggedWidth + spacing
        }
        return 0
    }
}

/// Long press that keeps reporting the finger position until release. Unlike system drag and drop it shows no
/// copy badge, and unlike a SwiftUI drag gesture it leaves scrolling of the surrounding strip intact.
struct ExerciseReorderGesture: UIGestureRecognizerRepresentable {
    enum Phase {
        case began
        case changed
        case ended
        case cancelled
    }

    /// Named coordinate spaces: `strip` moves with the scrolled content, `viewport` is the visible area.
    let strip: String
    let viewport: String
    let onEvent: (_ phase: Phase, _ stripX: CGFloat, _ viewportX: CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.35
        return recognizer
    }

    func handleUIGestureRecognizerAction(
        _ recognizer: UILongPressGestureRecognizer,
        context: Context
    ) {
        let phase: Phase
        switch recognizer.state {
        case .began: phase = .began
        case .changed: phase = .changed
        case .ended: phase = .ended
        case .cancelled, .failed: phase = .cancelled
        default: return
        }
        onEvent(
            phase,
            context.converter.location(in: .named(strip)).x,
            context.converter.location(in: .named(viewport)).x
        )
    }
}
