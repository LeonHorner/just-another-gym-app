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
        case .system: return String(appLocalized: "System")
        case .light: return String(appLocalized: "Light")
        case .dark: return String(appLocalized: "Dark")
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
        case .system: return String(appLocalized: "System")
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
}

/// Persisted UI preferences stored locally in `UserDefaults`.
@MainActor
@Observable
final class AppPreferences {
    nonisolated static let appearanceKey = "app.appearance"
    nonisolated static let lastBackupKey = "backup.last"
    nonisolated static let bodyWeightKey = "app.bodyWeight"
    nonisolated static let languageKey = "app.language"
    nonisolated static let appleLanguagesKey = "AppleLanguages"

    /// The iPhone's language setting for this app, kept while the app overrides it.
    nonisolated static let systemLanguagesKey = "app.systemLanguages"

    private let userDefaults: UserDefaults
    private let defaultsDomain: String
    private let localization: AppLocalization

    var appearance: AppAppearance {
        didSet {
            userDefaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        }
    }

    var language: AppLanguage {
        didSet {
            guard language != oldValue else { return }
            userDefaults.set(language.rawValue, forKey: Self.languageKey)
            overrideSystemLanguages(previous: oldValue)
            localization.update(to: .stored(in: userDefaults))
        }
    }

    /// When a backup was last saved or shared.
    var lastBackupAt: Date? {
        didSet {
            userDefaults.set(lastBackupAt, forKey: Self.lastBackupKey)
        }
    }

    /// Without it the app shows nothing about body weight; logged entries can still exist.
    var tracksBodyWeight: Bool {
        didSet {
            userDefaults.set(tracksBodyWeight, forKey: Self.bodyWeightKey)
        }
    }

    var restNotification: RestNotificationSettings {
        didSet {
            restNotification.store(in: userDefaults)
        }
    }

    /// `defaultsDomain` is the domain that `userDefaults` writes to.
    init(
        userDefaults: UserDefaults = .standard,
        defaultsDomain: String = Bundle.main.bundleIdentifier ?? "",
        localization: AppLocalization = .shared
    ) {
        self.userDefaults = userDefaults
        self.defaultsDomain = defaultsDomain
        self.localization = localization

        let storedAppearance =
            userDefaults.string(forKey: Self.appearanceKey)
            .flatMap(AppAppearance.init(rawValue:)) ?? .system
        let storedLanguage =
            userDefaults.string(forKey: Self.languageKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? .system

        self.appearance = storedAppearance
        self.language = storedLanguage
        self.tracksBodyWeight = userDefaults.object(forKey: Self.bodyWeightKey) as? Bool ?? true
        self.restNotification = .stored(in: userDefaults)
        self.lastBackupAt = userDefaults.object(forKey: Self.lastBackupKey) as? Date
    }

    var effectiveLocale: Locale {
        localization.current.locale
    }

    /// Sets the language that iOS uses for its own texts in the app from the next launch on.
    /// Going back to the system language restores the one chosen for this app in the iPhone settings.
    private func overrideSystemLanguages(previous: AppLanguage) {
        if previous == .system {
            let appDomain = userDefaults.persistentDomain(forName: defaultsDomain)
            userDefaults.set(appDomain?[Self.appleLanguagesKey], forKey: Self.systemLanguagesKey)
        }
        if let code = language.languageCode {
            userDefaults.set([code], forKey: Self.appleLanguagesKey)
        } else if let systemLanguages = userDefaults.stringArray(forKey: Self.systemLanguagesKey) {
            userDefaults.set(systemLanguages, forKey: Self.appleLanguagesKey)
        } else {
            userDefaults.removeObject(forKey: Self.appleLanguagesKey)
        }
    }
}

extension EnvironmentValues {
    /// Whether the user wants to see body weights at all. Turned off in the settings.
    @Entry var tracksBodyWeight = true
    /// Whether a workout is running. Its exercises refer to variants, which must not disappear.
    @Entry var isWorkoutRunning = false
    /// Training day of the running workout; nil without a workout and for a free one.
    @Entry var runningTrainingDayId: UUID?
    /// Planned single workout that is running; nil without a workout and for every other one.
    @Entry var runningPlannedWorkoutId: UUID?
}
