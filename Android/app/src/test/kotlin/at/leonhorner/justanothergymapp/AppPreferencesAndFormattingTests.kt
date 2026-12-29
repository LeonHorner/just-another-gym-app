package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppLanguage
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.BackupSharing
import at.leonhorner.justanothergymapp.data.CustomRestSound
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import java.io.File
import java.time.Instant
import java.time.ZoneOffset
import java.util.Locale
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class AppPreferencesAndFormattingTests {
    @Test
    fun persistsAppearanceAndInvokesLocaleCallback() {
        val backend = InMemoryPreferenceBackend()
        val appliedTags = mutableListOf<String?>()
        val prefs = AppPreferences(backend) { appliedTags.add(it) }

        assertEquals(AppAppearance.SYSTEM, prefs.state.value.appearance)
        assertEquals(AppLanguage.SYSTEM, prefs.state.value.language)

        prefs.setAppearance(AppAppearance.DARK)
        prefs.setLanguage(AppLanguage.GERMAN)
        assertEquals(listOf<String?>("de"), appliedTags)

        val reloaded = AppPreferences(backend)
        assertEquals(AppAppearance.DARK, reloaded.state.value.appearance)
        assertEquals(AppLanguage.GERMAN, reloaded.state.value.language)

        prefs.setLanguage(AppLanguage.SYSTEM)
        assertNull(appliedTags.last())
    }

    @Test
    fun remembersTheLastBackup() {
        val backend = InMemoryPreferenceBackend()
        val prefs = AppPreferences(backend)
        assertNull(prefs.state.value.lastBackupAt)

        val savedAt = Instant.ofEpochSecond(1_800_000_000)
        prefs.setLastBackup(savedAt)

        assertEquals(savedAt, prefs.state.value.lastBackupAt)
        assertEquals(savedAt, AppPreferences(backend).state.value.lastBackupAt)
    }

    @Test
    fun bodyWeightIsTrackedUntilItIsTurnedOff() {
        val backend = InMemoryPreferenceBackend()
        assertTrue(AppPreferences(backend).state.value.tracksBodyWeight)

        AppPreferences(backend).setTracksBodyWeight(false)
        assertFalse(AppPreferences(backend).state.value.tracksBodyWeight)
    }

    @Test
    fun theRestNotificationIsOnWithTheDefaultSoundUntilThatIsChanged() {
        val backend = InMemoryPreferenceBackend()
        assertEquals(
            RestNotificationSettings(isOn = true, sound = RestNotificationSound.STANDARD),
            AppPreferences(backend).state.value.restNotification,
        )

        val changed =
            RestNotificationSettings(
                isOn = false,
                sound = RestNotificationSound.CUSTOM,
                customSound = CustomRestSound("copy.mp3", "Airhorn"),
            )
        AppPreferences(backend).setRestNotification(changed)
        assertEquals(changed, AppPreferences(backend).state.value.restNotification)
    }

    @Test
    fun aSharedBackupIsWrittenCompletelyAndReplacesTheEarlierFile(@TempDir dir: File) {
        val large = "x".repeat(3_000_000)
        val directory = File(dir, "backup")

        BackupSharing.writeFile(directory, "old.json", "old")
        val file =
            BackupSharing.writeFile(
                directory,
                BackupSharing.fileName(Instant.ofEpochSecond(1_800_000_000), ZoneOffset.UTC),
                large,
            )

        assertEquals(
            listOf("just-another-gym-app-backup-2027-01-15.json"),
            directory.list()?.toList(),
        )
        assertEquals(large, file.readText())
    }

    @Test
    fun convertsStoredKilogramsToTheShownUnit() {
        val set = WorkoutSet(SetType.working, weight = 80.0, reps = 8)
        assertEquals(
            "176.4 lb",
            AppFormatting.formatWeight(80.0, unit = WeightUnit.lb, locale = Locale.US),
        )
        assertEquals(
            "80 kg",
            AppFormatting.formatWeight(80.0, unit = WeightUnit.kg, locale = Locale.US),
        )
        assertEquals("22322 lb", AppFormatting.formatVolume(10125.0, WeightUnit.lb, Locale.US))
        assertEquals(
            "176.4 × 8",
            AppFormatting.formatSetCompact(set, unit = WeightUnit.lb, locale = Locale.US),
        )
        assertEquals(
            "−176.4",
            AppFormatting.formatSignedWeightCell(
                80.0,
                WeightKind.assisted,
                WeightUnit.lb,
                Locale.US,
            ),
        )
    }

    @Test
    fun formatsWeightsMachineLoadsDurationsAndDecimals() {
        assertEquals(
            "−25 kg",
            AppFormatting.formatWeight(25.0, WeightKind.assisted, WeightUnit.kg, Locale.US),
        )
        assertEquals(
            "+15 kg",
            AppFormatting.formatWeight(15.0, WeightKind.added, WeightUnit.kg, Locale.US),
        )
        assertEquals(
            "BW",
            AppFormatting.formatWeight(null, WeightKind.bodyweight, WeightUnit.kg, Locale.US),
        )
        assertEquals(
            "KGw × 8",
            AppFormatting.formatSetCompact(
                WorkoutSet(SetType.working, reps = 8),
                WeightKind.bodyweight,
                WeightUnit.kg,
                Locale.GERMANY,
            ),
        )

        val assisted =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Dip",
                weightKind = WeightKind.assisted,
                baseWeight = 35.0,
            )
        val breakdown = assisted.machineLoadBreakdown(25.0)!!
        assertEquals(
            "On machine: −60 kg",
            AppFormatting.formatMachineLoadCue(
                breakdown,
                WeightUnit.kg,
                isGerman = false,
                locale = Locale.US,
            ),
        )
        assertEquals(
            "Am Gerät: −60 kg",
            AppFormatting.formatMachineLoadCue(
                breakdown,
                WeightUnit.kg,
                isGerman = true,
                locale = Locale.GERMANY,
            ),
        )

        assertEquals("1h 15m", AppFormatting.formatDuration(4500))
        assertEquals("1:30", AppFormatting.formatCountdown(90))
        assertEquals(62.5, AppFormatting.parseDecimalInput("62,5"))
    }

    @Test
    fun weeklySetsHaveOneDecimalAndRoundHalvesUp() {
        assertEquals(1.1, AppFormatting.roundSetCount(1.12), 0.0)
        assertEquals(2.3, AppFormatting.roundSetCount(2.25), 0.0)
        assertEquals(1.0, AppFormatting.roundSetCount(1.04), 0.0)
    }
}
