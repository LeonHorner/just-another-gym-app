import Foundation
import SwiftUI
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("App appearance and language preferences")
struct AppPreferencesTests {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "test.preferences.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    /// Uses its own localization, so that tests never change the language of the host app.
    private func makePreferences(_ defaults: UserDefaults, _ suiteName: String) -> AppPreferences {
        AppPreferences(
            userDefaults: defaults,
            defaultsDomain: suiteName,
            localization: AppLocalization(.stored(in: defaults))
        )
    }

    @Test("defaults to system appearance and system language")
    func defaultsToSystem() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        #expect(prefs.appearance == .system)
        #expect(prefs.appearance.colorScheme == nil)
        #expect(prefs.language == .system)
        #expect(prefs.language.languageCode == nil)
    }

    @Test("remembers when the last backup was saved or shared")
    func lastBackup() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        #expect(prefs.lastBackupAt == nil)

        let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
        prefs.lastBackupAt = savedAt
        #expect(makePreferences(defaults, suiteName).lastBackupAt == savedAt)
    }

    @Test("tracks the body weight until it is turned off")
    func tracksBodyWeight() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        #expect(prefs.tracksBodyWeight)
        prefs.tracksBodyWeight = false
        #expect(!makePreferences(defaults, suiteName).tracksBodyWeight)
    }

    @Test("the rest notification is on with the default sound until that is changed")
    func restNotification() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        #expect(prefs.restNotification == RestNotificationSettings(isOn: true, sound: .standard))

        prefs.restNotification.sound = .silent
        prefs.restNotification.isOn = false
        #expect(
            makePreferences(defaults, suiteName).restNotification
                == RestNotificationSettings(isOn: false, sound: .silent)
        )
    }

    @Test("a shared backup is written to a file with its date")
    func backupFile() throws {
        let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(
            BackupFile.name(at: savedAt, timeZone: .gmt)
                == "just-another-gym-app-backup-2027-01-15.json"
        )

        let content = Data("backup".utf8)
        let url = try BackupFile.writeTemporary(content, at: savedAt)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try Data(contentsOf: url) == content)
    }

    @Test("persists appearance changes across instances")
    func persistsAppearance() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        prefs.appearance = .light
        #expect(prefs.appearance.colorScheme == .light)

        let reloadedLight = makePreferences(defaults, suiteName)
        #expect(reloadedLight.appearance == .light)
        #expect(reloadedLight.appearance.colorScheme == .light)

        reloadedLight.appearance = .dark
        let reloadedDark = makePreferences(defaults, suiteName)
        #expect(reloadedDark.appearance == .dark)
        #expect(reloadedDark.appearance.colorScheme == .dark)

        reloadedDark.appearance = .system
        let reloadedSystem = makePreferences(defaults, suiteName)
        #expect(reloadedSystem.appearance == .system)
        #expect(reloadedSystem.appearance.colorScheme == nil)
    }

    @Test("persists language override, updates AppleLanguages, and clears on system")
    func persistsLanguageAndAppleLanguages() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = makePreferences(defaults, suiteName)
        prefs.language = .german
        #expect(defaults.stringArray(forKey: AppPreferences.appleLanguagesKey) == ["de"])
        #expect(prefs.effectiveLocale.identifier == "de")

        let reloaded = makePreferences(defaults, suiteName)
        #expect(reloaded.language == .german)

        reloaded.language = .english
        #expect(defaults.stringArray(forKey: AppPreferences.appleLanguagesKey) == ["en"])
        #expect(reloaded.effectiveLocale.identifier == "en")

        reloaded.language = .system
        #expect(
            defaults.persistentDomain(forName: suiteName)?[AppPreferences.appleLanguagesKey] == nil
        )
        #expect(AppLanguage.storedLanguage(in: defaults) == .system)
    }

    @Test(
        "going back to the system language restores the language chosen for the app in the iPhone settings"
    )
    func restoresSystemLanguage() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["de-AT", "en-AT"], forKey: AppPreferences.appleLanguagesKey)
        let localization = AppLocalization(.stored(in: defaults))
        let prefs = AppPreferences(
            userDefaults: defaults,
            defaultsDomain: suiteName,
            localization: localization
        )
        #expect(localization.current.code == "de")

        prefs.language = .english
        #expect(localization.current.code == "en")

        prefs.language = .system
        #expect(localization.current.code == "de")
        #expect(
            defaults.stringArray(forKey: AppPreferences.appleLanguagesKey) == ["de-AT", "en-AT"]
        )
    }
}

@Suite("App localization")
struct AppLocalizationTests {
    private static func localization(
        _ language: AppLanguage,
        preferredLanguages: [String] = ["en-US"]
    ) -> AppLocalization {
        AppLocalization(
            ResolvedLanguage(
                language: language,
                preferredLanguages: preferredLanguages,
                systemLocale: Locale(identifier: "en_AT")
            )
        )
    }

    @Test(
        "looks texts up in the selected language",
        arguments: [
            (AppLanguage.english, ["de-AT"], "Rest finished"),
            (.german, ["en-US"], "Pause vorbei"),
            (.system, ["de-AT", "en-AT"], "Pause vorbei"),
            (.system, ["en-GB", "de"], "Rest finished"),
            (.system, ["fr-FR", "de-DE"], "Pause vorbei"),
            (.system, ["fr-FR"], "Rest finished"),
            (.system, [], "Rest finished"),
        ]
    )
    func lookup(language: AppLanguage, preferredLanguages: [String], expected: String) {
        let localization = Self.localization(language, preferredLanguages: preferredLanguages)
        #expect(localization.string("Rest finished") == expected)
    }

    @Test("fills in values and picks the plural form of the selected language")
    func plurals() {
        let localization = Self.localization(.german)
        #expect(
            localization.string("\(1) logged sets will be lost.")
                == "1 abgehakter Satz geht verloren."
        )
        #expect(
            localization.string("\(2) logged sets will be lost.")
                == "2 abgehakte Sätze gehen verloren."
        )
        localization.update(to: Self.localization(.english).current)
        #expect(
            localization.string("\(1) logged sets will be lost.") == "1 logged set will be lost."
        )
    }

    @Test("a change at runtime notifies the views that read a text")
    func notifiesObservers() async {
        let localization = Self.localization(.english)
        await confirmation { changed in
            withObservationTracking {
                _ = localization.string("Rest finished")
            } onChange: {
                changed()
            }
            localization.update(to: Self.localization(.german).current)
        }
        #expect(localization.string("Rest finished") == "Pause vorbei")
    }

    @Test("dates use the app language and keep the region of the iPhone")
    func dateLocale() {
        let german = Self.localization(.german).current
        #expect(german.locale.identifier == "de")
        #expect(german.dateLocale.language.languageCode?.identifier == "de")
        #expect(german.dateLocale.region?.identifier == "AT")
    }
}
