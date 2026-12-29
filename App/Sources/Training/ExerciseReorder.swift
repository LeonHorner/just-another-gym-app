import SwiftUI
import UIKit

/// Live state while an exercise pill is dragged to a new position in the exercise strip.
struct ExerciseReorderDrag: Equatable {
    let exerciseId: UUID
    let sourceIndex: Int
    /// Position in the scrolled content where the drag began.
    let startX: CGFloat
    /// Position in the visible part of the strip.
    var fingerX: CGFloat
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

/// Visible part of the exercise strip.
struct ExerciseStripScroll: Equatable {
    var offset: CGFloat = 0
    var maxOffset: CGFloat = 0
    var width: CGFloat = 0
}

/// Speed of the strip while a dragged pill is held near one of its edges.
enum ExerciseStripAutoScroll {
    static let edge: CGFloat = 56
    /// Points per second.
    static let minSpeed: CGFloat = 40
    static let maxSpeed: CGFloat = 400
    static let reducedMotionSpeed: CGFloat = 120

    /// Points per second, negative towards the start. Grows slowly at first, so that a pill can be placed between
    /// neighbors that were not visible. With reduced motion the speed is constant.
    static func velocity(fingerX: CGFloat, width: CGFloat, reduceMotion: Bool) -> CGFloat {
        let distance = min(fingerX, width - fingerX)
        guard width > 0, distance < edge else { return 0 }
        let direction: CGFloat = fingerX < width / 2 ? -1 : 1
        if reduceMotion { return direction * reducedMotionSpeed }
        let depth = min(1, (edge - distance) / edge)
        return direction * (minSpeed + (maxSpeed - minSpeed) * depth * depth)
    }

    /// Offset after `duration` seconds, never beyond the ends of the strip.
    static func offset(
        after duration: TimeInterval,
        velocity: CGFloat,
        in scroll: ExerciseStripScroll
    )
        -> CGFloat
    {
        min(max(scroll.offset + velocity * duration, 0), max(scroll.maxOffset, 0))
    }
}

/// Calls back once per displayed frame, also while the finger rests.
@MainActor
final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private var onFrame: ((_ duration: TimeInterval) -> Void)?

    var isRunning: Bool { link != nil }

    func start(onFrame: @escaping (_ duration: TimeInterval) -> Void) {
        stop()
        self.onFrame = onFrame
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Required before release, because the display link retains its target.
    func stop() {
        link?.invalidate()
        link = nil
        onFrame = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        onFrame?(link.targetTimestamp - link.timestamp)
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

    /// Named coordinate space of the visible area.
    let viewport: String
    let onEvent: (_ phase: Phase, _ fingerX: CGFloat) -> Void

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
        onEvent(phase, context.converter.location(in: .named(viewport)).x)
    }
}
