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

    companion object {
        const val BODY_WEIGHT_KEY = "app.bodyWeight"
        const val LAST_BACKUP_KEY = "backup.last"
        const val APPEARANCE_KEY = "app.appearance"
        const val LANGUAGE_KEY = "app.language"
    }
}
