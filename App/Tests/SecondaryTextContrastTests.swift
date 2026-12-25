import Testing
import UIKit

@testable import JustAnotherGymApp

/// A combination of the settings that change the colors of the system.
struct Appearance: Sendable, CustomTestStringConvertible {
    let style: UIUserInterfaceStyle
    let contrast: UIAccessibilityContrast
    let level: UIUserInterfaceLevel

    static let all: [Appearance] = [UIUserInterfaceStyle.light, .dark].flatMap { style in
        [UIAccessibilityContrast.normal, .high].flatMap { contrast in
            [UIUserInterfaceLevel.base, .elevated].map { level in
                Appearance(style: style, contrast: contrast, level: level)
            }
        }
    }

    var traits: UITraitCollection {
        UITraitCollection { traits in
            traits.userInterfaceStyle = style
            traits.accessibilityContrast = contrast
            traits.userInterfaceLevel = level
        }
    }

    var testDescription: String {
        [
            style == .dark ? "dark" : "light",
            contrast == .high ? "increased contrast" : "standard contrast",
            level == .elevated ? "in a sheet" : "on a screen",
        ].joined(separator: ", ")
    }
}

/// The backgrounds that text of the app stands on.
enum TextBackground: String, CaseIterable, Sendable {
    case screen, secondaryScreen, tertiaryScreen, list, listRow, insideListRow

    var color: UIColor {
        switch self {
        case .screen: .systemBackground
        case .secondaryScreen: .secondarySystemBackground
        case .tertiaryScreen: .tertiarySystemBackground
        case .list: .systemGroupedBackground
        case .listRow: .secondarySystemGroupedBackground
        case .insideListRow: .tertiarySystemGroupedBackground
        }
    }
}

@Suite("Contrast of secondary text")
@MainActor
struct SecondaryTextContrastTests {
    /// Relative luminance as defined by WCAG 2.2.
    private func luminance(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGFloat {
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Contrast ratio of `text`, which may let the background shine through, on `background`.
    private func contrast(of text: UIColor, on background: UIColor) -> CGFloat {
        var textRed: CGFloat = 0
        var textGreen: CGFloat = 0
        var textBlue: CGFloat = 0
        var textAlpha: CGFloat = 0
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        text.getRed(&textRed, green: &textGreen, blue: &textBlue, alpha: &textAlpha)
        background.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let textLuminance = luminance(
            red: textAlpha * textRed + (1 - textAlpha) * red,
            green: textAlpha * textGreen + (1 - textAlpha) * green,
            blue: textAlpha * textBlue + (1 - textAlpha) * blue
        )
        let backgroundLuminance = luminance(red: red, green: green, blue: blue)
        return (max(textLuminance, backgroundLuminance) + 0.05)
            / (min(textLuminance, backgroundLuminance) + 0.05)
    }

    @Test("black on white has the highest contrast, 21:1")
    func contrastOfBlackOnWhite() {
        let ratio = contrast(of: .black, on: .white)

        #expect(abs(ratio - 21) < 0.01)
    }

    @Test("text that lets half of a white background through has the contrast of the mixed gray")
    func contrastOfTranslucentText() {
        let ratio = contrast(of: UIColor(white: 0, alpha: 0.5), on: .white)

        #expect(abs(ratio - contrast(of: UIColor(white: 0.5, alpha: 1), on: .white)) < 0.01)
    }

    @Test(
        "secondary text has a contrast of at least 4.5:1",
        arguments: Appearance.all,
        TextBackground.allCases
    )
    func contrastOfSecondaryText(appearance: Appearance, background: TextBackground) {
        let traits = appearance.traits

        let ratio = contrast(
            of: SecondaryText.uiColor.resolvedColor(with: traits),
            on: background.color.resolvedColor(with: traits)
        )

        #expect(ratio >= 4.5)
    }
}
