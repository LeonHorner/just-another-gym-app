package at.leonhorner.justanothergymapp.data

import android.content.SharedPreferences
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class AppAppearance(val rawValue: String) {
    SYSTEM("system"),
    LIGHT("light"),
    DARK("dark");

    companion object {
        fun fromRaw(raw: String?): AppAppearance =
            entries.firstOrNull { it.rawValue == raw } ?: SYSTEM
    }
}

enum class AppLanguage(val rawValue: String, val languageTag: String?) {
    SYSTEM("system", null),
    ENGLISH("en", "en"),
    GERMAN("de", "de");

    companion object {
        fun fromRaw(raw: String?): AppLanguage =
            entries.firstOrNull { it.rawValue == raw } ?: SYSTEM
    }
}

/** How the alert at the end of a rest sounds. */
enum class RestNotificationSound(val rawValue: String) {
    STANDARD("standard"),
    BELL("bell"),
    GONG("gong"),
    BOXING("boxing"),
    WHISTLE("whistle"),
    COUNTDOWN("countdown"),
    SOFT("soft"),
    SILENT("silent"),
    /** The audio file in [RestNotificationSettings.customSound]. */
    CUSTOM("custom");

    companion object {
        fun fromRaw(raw: String?): RestNotificationSound =
            entries.firstOrNull { it.rawValue == raw } ?: STANDARD
    }
}

/**
 * Whether and how the end of a rest is announced while the app is not open. The rest timer, the
 * workout notification and the feedback in the open app do not depend on it.
 */
data class RestNotificationSettings(
    val isOn: Boolean = true,
    /** Kept while the alert is off. */
    val sound: RestNotificationSound = RestNotificationSound.STANDARD,
    /** Kept while another sound is chosen. */
    val customSound: CustomRestSound? = null,
) {
    /** The sounds to choose from. */
    val sounds: List<RestNotificationSound>
        get() =
            RestNotificationSound.entries.filter {
                it != RestNotificationSound.CUSTOM || customSound != null
            }
}

interface PreferenceBackend {
    fun getString(key: String): String?

    fun putString(key: String, value: String?)
}

class SharedPreferencesBackend(private val prefs: SharedPreferences) : PreferenceBackend {
    override fun getString(key: String): String? = prefs.getString(key, null)

    override fun putString(key: String, value: String?) {
        prefs
            .edit()
            .apply {
                if (value == null) remove(key) else putString(key, value)
            }
            .apply()
    }
}

class InMemoryPreferenceBackend : PreferenceBackend {
    private val map = HashMap<String, String>()

    override fun getString(key: String): String? = map[key]

    override fun putString(key: String, value: String?) {
        if (value == null) map.remove(key) else map[key] = value
    }
}

data class AppPreferencesState(
    val appearance: AppAppearance = AppAppearance.SYSTEM,
    val language: AppLanguage = AppLanguage.SYSTEM,
    val lastBackupAt: Instant? = null,
    /** Without it the app shows nothing about body weight; logged entries can still exist. */
    val tracksBodyWeight: Boolean = true,
    val restNotification: RestNotificationSettings = RestNotificationSettings(),
)

/** Persists appearance, language and the time of the last backup locally. */
class AppPreferences(
    private val backend: PreferenceBackend,
    private val onApplyLocaleTag: (String?) -> Unit = {},
) {
    private val _state =
        MutableStateFlow(
            AppPreferencesState(
                appearance = AppAppearance.fromRaw(backend.getString(APPEARANCE_KEY)),
                language = AppLanguage.fromRaw(backend.getString(LANGUAGE_KEY)),
                lastBackupAt =
                    backend.getString(LAST_BACKUP_KEY)?.toLongOrNull()?.let(Instant::ofEpochSecond),
                tracksBodyWeight = backend.getString(BODY_WEIGHT_KEY) != "off",
                restNotification =
                    RestNotificationSettings(
                        isOn = backend.getString(REST_NOTIFICATION_KEY) != "off",
                        sound =
                            RestNotificationSound.fromRaw(
                                backend.getString(REST_NOTIFICATION_SOUND_KEY)
                            ),
                        customSound =
                            backend.getString(REST_NOTIFICATION_CUSTOM_FILE_KEY)?.let { file ->
                                val title = backend.getString(REST_NOTIFICATION_CUSTOM_TITLE_KEY)
                                CustomRestSound(file, title ?: file)
                            },
                    ),
            )
        )
    val state: StateFlow<AppPreferencesState> = _state.asStateFlow()

    fun setAppearance(appearance: AppAppearance) {
        backend.putString(APPEARANCE_KEY, appearance.rawValue)
        _state.value = _state.value.copy(appearance = appearance)
    }

    fun setLanguage(language: AppLanguage) {
        backend.putString(LANGUAGE_KEY, language.rawValue)
        _state.value = _state.value.copy(language = language)
        onApplyLocaleTag(language.languageTag)
    }

    /** Remembers when a backup was last saved or shared. */
    fun setLastBackup(at: Instant) {
        backend.putString(LAST_BACKUP_KEY, at.epochSecond.toString())
        _state.value = _state.value.copy(lastBackupAt = Instant.ofEpochSecond(at.epochSecond))
    }

    fun setTracksBodyWeight(isOn: Boolean) {
        backend.putString(BODY_WEIGHT_KEY, if (isOn) null else "off")
        _state.value = _state.value.copy(tracksBodyWeight = isOn)
    }

    fun setRestNotification(settings: RestNotificationSettings) {
        backend.putString(REST_NOTIFICATION_KEY, if (settings.isOn) null else "off")
        backend.putString(REST_NOTIFICATION_SOUND_KEY, settings.sound.rawValue)
        backend.putString(REST_NOTIFICATION_CUSTOM_FILE_KEY, settings.customSound?.fileName)
        backend.putString(REST_NOTIFICATION_CUSTOM_TITLE_KEY, settings.customSound?.title)
        _state.value = _state.value.copy(restNotification = settings)
    }

    companion object {
        const val REST_NOTIFICATION_KEY = "app.restNotification"
        const val REST_NOTIFICATION_SOUND_KEY = "app.restNotificationSound"
        const val REST_NOTIFICATION_CUSTOM_FILE_KEY = "app.restNotificationCustomFile"
        const val REST_NOTIFICATION_CUSTOM_TITLE_KEY = "app.restNotificationCustomTitle"
        const val BODY_WEIGHT_KEY = "app.bodyWeight"
        const val LAST_BACKUP_KEY = "backup.last"
        const val APPEARANCE_KEY = "app.appearance"
        const val LANGUAGE_KEY = "app.language"
    }
}
