import Foundation
import Observation
import Synchronization

/// The language that is shown for an `AppLanguage` setting, with the matching locales.
struct ResolvedLanguage: Equatable, Sendable {
    let code: String
    /// Locale for numbers and system controls.
    let locale: Locale
    /// Locale for dates and times: the app language with the region and clock format of the iPhone.
    let dateLocale: Locale

    init(
        language: AppLanguage,
        preferredLanguages: [String],
        systemLocale: Locale = .autoupdatingCurrent
    ) {
        let code = language.languageCode ?? Self.firstSupportedCode(in: preferredLanguages)
        self.code = code
        // iOS picks the language of the current locale at launch, so it can differ from the shown one.
        if systemLocale.language.languageCode?.identifier == code {
            dateLocale = systemLocale
        } else {
            var components = Locale.Components(locale: systemLocale)
            components.languageComponents.languageCode = Locale.LanguageCode(code)
            components.languageComponents.script = nil
            dateLocale = Locale(components: components)
        }
        locale = language == .system ? dateLocale : Locale(identifier: code)
    }

    private static func firstSupportedCode(in preferredLanguages: [String]) -> String {
        preferredLanguages.lazy
            .compactMap { Locale.Language(identifier: $0).languageCode?.identifier }
            .first(where: LocalizedText.supportedLanguageCodes.contains) ?? "en"
    }

    static func stored(in userDefaults: UserDefaults) -> ResolvedLanguage {
        ResolvedLanguage(
            language: AppLanguage.storedLanguage(in: userDefaults),
            // Read from the defaults, because the bundle keeps the languages it was launched with.
            preferredLanguages: userDefaults.stringArray(forKey: AppPreferences.appleLanguagesKey)
                ?? Locale.preferredLanguages
        )
    }
}

/// The current app language. SwiftUI views that read it, directly or through `String(appLocalized:)`
/// and `AppFormatting`, update when it changes.
final class AppLocalization: Observable, Sendable {
    static let shared = AppLocalization(.stored(in: .standard))

    private let registrar = ObservationRegistrar()
    private let storage: Mutex<ResolvedLanguage>

    init(_ language: ResolvedLanguage) {
        storage = Mutex(language)
    }

    var current: ResolvedLanguage {
        registrar.access(self, keyPath: \.current)
        return storage.withLock { $0 }
    }

    func update(to language: ResolvedLanguage) {
        guard storage.withLock({ $0 }) != language else { return }
        registrar.withMutation(of: self, keyPath: \.current) {
            storage.withLock { $0 = language }
        }
    }

    func string(_ key: String.LocalizationValue) -> String {
        LocalizedText.string(key, languageCode: current.code)
    }
}

extension String {
    /// Text from the String Catalog in the language selected in the settings.
    /// Use this instead of `String(localized:)`, which keeps the language of the app launch.
    init(appLocalized key: String.LocalizationValue) {
        self = AppLocalization.shared.string(key)
    }
}
