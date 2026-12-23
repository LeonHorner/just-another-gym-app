import Foundation

/// Looks up String Catalog texts in a given language instead of the one iOS chose when the process started.
/// Compiled into the app and the Live Activity extension.
enum LocalizedText {
    static let supportedLanguageCodes = ["en", "de"]

    /// `Bundle` is thread-safe but not marked as `Sendable` in every SDK.
    private struct LanguageBundle: @unchecked Sendable {
        let bundle: Bundle
    }

    private static let bundles: [String: LanguageBundle] = {
        var bundles: [String: LanguageBundle] = [:]
        for code in supportedLanguageCodes {
            guard let url = Bundle.main.url(forResource: code, withExtension: "lproj"),
                let bundle = Bundle(url: url)
            else { continue }
            bundles[code] = LanguageBundle(bundle: bundle)
        }
        return bundles
    }()

    static func string(_ key: String.LocalizationValue, languageCode: String) -> String {
        String(
            localized: key,
            bundle: bundles[languageCode]?.bundle ?? .main,
            locale: Locale(identifier: languageCode)
        )
    }
}
