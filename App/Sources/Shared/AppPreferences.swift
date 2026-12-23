import Foundation
import Observation
import SwiftUI

/// User-selectable color appearance for the app.
enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var localizedTitle: String {
        switch self {
        case .system: return String(localized: "System")
        case .light: return String(localized: "Light")
        case .dark: return String(localized: "Dark")
        }
    }
}

/// User-selectable app language override. Explicit language values use native endonyms
/// so users can always recognize their language regardless of the current UI language.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case german = "de"

    var id: String { rawValue }

    var languageCode: String? {
        switch self {
        case .system: return nil
        case .english: return "en"
        case .german: return "de"
        }
    }

    var localizedTitle: String {
        switch self {
        case .system: return String(localized: "System")
        case .english: return "English"
        case .german: return "Deutsch"
        }
    }

    static func storedLanguage(in userDefaults: UserDefaults = .standard) -> AppLanguage {
        guard let raw = userDefaults.string(forKey: AppPreferences.languageKey),
            let parsed = AppLanguage(rawValue: raw)
        else { return .system }
        return parsed
    }

    static func resolvedLocale(in userDefaults: UserDefaults = .standard) -> Locale {
        if let code = storedLanguage(in: userDefaults).languageCode {
            return Locale(identifier: code)
        }
        return .autoupdatingCurrent
    }
}

/// Persisted UI preferences (appearance and language) stored locally in `UserDefaults`.
@MainActor
@Observable
final class AppPreferences {
    nonisolated static let appearanceKey = "app.appearance"
    nonisolated static let lastBackupKey = "backup.last"
    nonisolated static let languageKey = "app.language"
    nonisolated static let appleLanguagesKey = "AppleLanguages"

    private let userDefaults: UserDefaults
    let launchLanguageCode: String
    let launchLanguage: AppLanguage

    var appearance: AppAppearance {
        didSet {
            userDefaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        }
    }

    var language: AppLanguage {
        didSet {
            userDefaults.set(language.rawValue, forKey: Self.languageKey)
            if let code = language.languageCode {
                userDefaults.set([code], forKey: Self.appleLanguagesKey)
            } else {
                userDefaults.removeObject(forKey: Self.appleLanguagesKey)
            }
        }
    }

    /// When a backup was last saved or shared.
    var lastBackupAt: Date? {
        didSet {
            userDefaults.set(lastBackupAt, forKey: Self.lastBackupKey)
        }
    }

    init(
        userDefaults: UserDefaults = .standard,
        launchLanguageCode: String = AppPreferences.defaultLaunchLanguageCode()
    ) {
        self.userDefaults = userDefaults
        self.launchLanguageCode = launchLanguageCode.lowercased()

        let storedAppearance = userDefaults.string(forKey: Self.appearanceKey)
            .flatMap(AppAppearance.init(rawValue:)) ?? .system
        let storedLanguage = userDefaults.string(forKey: Self.languageKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? .system

        self.appearance = storedAppearance
        self.language = storedLanguage
        self.launchLanguage = storedLanguage
        self.lastBackupAt = userDefaults.object(forKey: Self.lastBackupKey) as? Date
    }

    var effectiveLocale: Locale {
        if let code = language.languageCode {
            return Locale(identifier: code)
        }
        return .autoupdatingCurrent
    }

    var requiresRestartForLanguageChange: Bool {
        if language == launchLanguage { return false }
        if let code = language.languageCode, code == launchLanguageCode { return false }
        return true
    }

    nonisolated static func defaultLaunchLanguageCode() -> String {
        guard let first = Bundle.main.preferredLocalizations.first else { return "en" }
        let prefix = String(first.lowercased().prefix(2))
        return prefix.isEmpty ? "en" : prefix
    }
}
