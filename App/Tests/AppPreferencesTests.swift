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

    @Test("defaults to system appearance and system language")
    func defaultsToSystem() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(prefs.appearance == .system)
        #expect(prefs.appearance.colorScheme == nil)
        #expect(prefs.language == .system)
        #expect(prefs.language.languageCode == nil)
        #expect(prefs.requiresRestartForLanguageChange == false)
    }

    @Test("remembers when the last backup was saved or shared")
    func lastBackup() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(prefs.lastBackupAt == nil)

        let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
        prefs.lastBackupAt = savedAt
        #expect(AppPreferences(userDefaults: defaults, launchLanguageCode: "en").lastBackupAt == savedAt)
    }

    @Test("a shared backup is written to a file with its date")
    func backupFile() throws {
        let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(BackupFile.name(at: savedAt, timeZone: .gmt) == "just-another-gym-app-backup-2027-01-15.json")

        let content = Data("backup".utf8)
        let url = try BackupFile.writeTemporary(content, at: savedAt)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try Data(contentsOf: url) == content)
    }

    @Test("persists appearance changes across instances")
    func persistsAppearance() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        prefs.appearance = .light
        #expect(prefs.appearance.colorScheme == .light)

        let reloadedLight = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(reloadedLight.appearance == .light)
        #expect(reloadedLight.appearance.colorScheme == .light)

        reloadedLight.appearance = .dark
        let reloadedDark = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(reloadedDark.appearance == .dark)
        #expect(reloadedDark.appearance.colorScheme == .dark)

        reloadedDark.appearance = .system
        let reloadedSystem = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(reloadedSystem.appearance == .system)
        #expect(reloadedSystem.appearance.colorScheme == nil)
    }

    @Test("persists language override, updates AppleLanguages, and clears on system")
    func persistsLanguageAndAppleLanguages() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        prefs.language = .german
        #expect(defaults.stringArray(forKey: AppPreferences.appleLanguagesKey) == ["de"])
        #expect(prefs.effectiveLocale.identifier == "de")

        let reloaded = AppPreferences(userDefaults: defaults, launchLanguageCode: "de")
        #expect(reloaded.language == .german)

        reloaded.language = .english
        #expect(defaults.stringArray(forKey: AppPreferences.appleLanguagesKey) == ["en"])
        #expect(reloaded.effectiveLocale.identifier == "en")

        reloaded.language = .system
        #expect(defaults.persistentDomain(forName: suiteName)?[AppPreferences.appleLanguagesKey] == nil)
        #expect(AppLanguage.storedLanguage(in: defaults) == .system)
    }

    @Test("tracks when an app restart is required for a language change")
    func restartHintTransitions() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Launched on System resolving to German
        let prefsFromSystemDE = AppPreferences(userDefaults: defaults, launchLanguageCode: "de")
        #expect(prefsFromSystemDE.requiresRestartForLanguageChange == false)
        prefsFromSystemDE.language = .german
        #expect(prefsFromSystemDE.requiresRestartForLanguageChange == false)
        prefsFromSystemDE.language = .english
        #expect(prefsFromSystemDE.requiresRestartForLanguageChange == true)
        prefsFromSystemDE.language = .system
        #expect(prefsFromSystemDE.requiresRestartForLanguageChange == false)

        // Launched with explicit English override
        defaults.set(AppLanguage.english.rawValue, forKey: AppPreferences.languageKey)
        let prefsFromEN = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        #expect(prefsFromEN.requiresRestartForLanguageChange == false)
        prefsFromEN.language = .system
        #expect(prefsFromEN.requiresRestartForLanguageChange == true)
        prefsFromEN.language = .german
        #expect(prefsFromEN.requiresRestartForLanguageChange == true)
        prefsFromEN.language = .english
        #expect(prefsFromEN.requiresRestartForLanguageChange == false)
    }

    @Test("AppFormatting respects explicit English and German language overrides")
    func appFormattingRespectsLanguageOverride() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(userDefaults: defaults, launchLanguageCode: "en")
        prefs.language = .german
        #expect(AppFormatting.currentLanguageIsGerman(userDefaults: defaults) == true)
        #expect(AppFormatting.effectiveLocale(userDefaults: defaults).identifier == "de")

        prefs.language = .english
        #expect(AppFormatting.currentLanguageIsGerman(userDefaults: defaults) == false)
        #expect(AppFormatting.effectiveLocale(userDefaults: defaults).identifier == "en")
    }
}
