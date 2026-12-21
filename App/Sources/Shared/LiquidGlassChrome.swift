import SwiftUI

/// Applies selective iOS 26 Liquid Glass strictly on floating navigation/chrome surfaces
/// with an automatic solid fallback when Reduce Transparency is enabled.
/// Content cards and workout set rows intentionally stay solid for high readability.
private struct LiquidGlassChromeModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(shape.fill(Color(.secondarySystemBackground)))
                .overlay(shape.strokeBorder(Color(.separator), lineWidth: 0.75))
        } else if let tint {
            content
                .glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            content
                .glassEffect(.regular.interactive(), in: shape)
        }
    }
}

extension View {
    func liquidGlassChrome<S: InsettableShape>(in shape: S, tint: Color? = nil) -> some View {
        modifier(LiquidGlassChromeModifier(shape: shape, tint: tint))
    }

    /// Solid card surface used for content cards, keeping legibility crisp in the gym.
    func solidCardStyle(cornerRadius: CGFloat = 16) -> some View {
        self
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
    }
}
