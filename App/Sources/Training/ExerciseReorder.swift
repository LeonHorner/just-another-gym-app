import SwiftUI
import UIKit

/// Live state while an exercise is dragged to a new position in the exercise strip.
struct ExerciseReorderDrag: Equatable {
    /// Exercise under the finger.
    let exerciseId: UUID
    /// The exercise with its superset, which moves as one.
    let source: ClosedRange<Int>
    let startX: CGFloat
    var translation: CGFloat = 0
    var targetIndex: Int
}

/// Geometry of the live preview: which slot the dragged exercise or superset takes and how far the others move aside.
enum ExerciseReorderLayout {
    static let spacing: CGFloat = 8

    /// Index at the far end of the farthest block whose center the leading edge of the dragged block has passed,
    /// or the start of `source` while none is passed. `blocks` are the single exercises and supersets of the strip.
    static func targetIndex(
        source: ClosedRange<Int>, translation: CGFloat, frames: [CGRect], blocks: [ClosedRange<Int>]
    ) -> Int {
        guard frames.indices.contains(source.upperBound) else { return source.lowerBound }
        func center(_ block: ClosedRange<Int>) -> CGFloat {
            (frames[block.lowerBound].minX + frames[block.upperBound].maxX) / 2
        }
        if translation > 0 {
            let leadingEdge = frames[source.upperBound].maxX + translation
            let passed = blocks.last { $0.lowerBound > source.upperBound && leadingEdge > center($0) }
            return passed?.upperBound ?? source.lowerBound
        }
        let leadingEdge = frames[source.lowerBound].minX + translation
        let passed = blocks.first { $0.upperBound < source.lowerBound && leadingEdge < center($0) }
        return passed?.lowerBound ?? source.lowerBound
    }

    /// Horizontal offset of the pill at `index` while the block `source` hovers over the slot `target`.
    static func displacement(of index: Int, source: ClosedRange<Int>, target: Int, draggedWidth: CGFloat) -> CGFloat {
        if index > source.upperBound && index <= target {
            return -(draggedWidth + spacing)
        }
        if index < source.lowerBound && index >= target {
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

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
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
