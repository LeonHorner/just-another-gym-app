import SwiftUI
import UIKit

/// The look of text that is less prominent than the text next to it: the text color, let through in part.
/// The system style `.secondary` has a contrast of about 3.4:1 in the light appearance, which is too little to
/// read comfortably. This look keeps at least 4.5:1 on the backgrounds of the system.
enum SecondaryText {
    /// Share of the text color that is shown.
    static func opacity(increasedContrast: Bool) -> Double {
        increasedContrast ? 0.75 : 0.6
    }

    static var uiColor: UIColor {
        UIColor { traits in
            UIColor.label.resolvedColor(with: traits)
                .withAlphaComponent(
                    opacity(increasedContrast: traits.accessibilityContrast == .high)
                )
        }
    }
}

extension Color {
    /// For text that is less prominent than the text next to it. Use it instead of `.secondary`. Unlike that
    /// style it does not follow the color of the text around it, so it is for the usual backgrounds only.
    static var secondaryText: Color { Color(uiColor: SecondaryText.uiColor) }
}

extension ShapeStyle where Self == Color {
    /// For text that is less prominent than the text next to it. Use it instead of `.secondary`.
    static var secondaryText: Color { Color.secondaryText }
}
