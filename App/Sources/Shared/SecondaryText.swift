import SwiftUI
import UIKit

/// The look of text that is less prominent than the text next to it.
enum SecondaryText {
    /// For places that need a color. Views use `.secondaryText`, which follows the color of the text around it.
    static var uiColor: UIColor {
        .secondaryLabel
    }

    static var color: Color {
        Color(uiColor: uiColor)
    }
}

/// Style for text that is less prominent than the text next to it.
struct SecondaryTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        HierarchicalShapeStyle.secondary
    }
}

extension ShapeStyle where Self == SecondaryTextStyle {
    /// For text that is less prominent than the text next to it.
    static var secondaryText: SecondaryTextStyle { SecondaryTextStyle() }
}
