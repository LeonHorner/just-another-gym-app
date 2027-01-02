package at.leonhorner.justanothergymapp

import android.app.Application
import android.content.Context
import android.os.Build
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppLanguage
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.SharedPreferencesBackend
import at.leonhorner.justanothergymapp.health.HealthConnect
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.training.trainingDayName
import java.io.File
import java.util.Locale
import kotlinx.coroutines.MainScope

class GymApplication : Application() {
    lateinit var store: GymStore
        private set

    lateinit var preferences: AppPreferences
        private set

    lateinit var sessionManager: ActiveWorkoutSessionManager
        private set

    lateinit var health: HealthSync
        private set

    override fun onCreate() {
        super.onCreate()
        val mediaStorage = LocalMediaStorage(filesDir)
        val localStorage = GymLocalStorage(filesDir)
        store = GymStore(storage = localStorage, mediaStorage = mediaStorage)

        val sharedPrefs = getSharedPreferences("gym_app_preferences", Context.MODE_PRIVATE)
        preferences =
            AppPreferences(
                backend = SharedPreferencesBackend(sharedPrefs),
                onApplyLocaleTag = { tag ->
                    val list =
                        if (tag == null) {
                            LocaleListCompat.getEmptyLocaleList()
                        } else {
                            LocaleListCompat.forLanguageTags(tag)
                        }
                    AppCompatDelegate.setApplicationLocales(list)
                },
            )

        applyLanguageToDefaultLocale()
        store.addStandardExercises(useGerman = usesGerman())

        health =
            HealthSync(
                store = store,
                client = HealthConnect(this),
                backend = SharedPreferencesBackend(sharedPrefs),
                scope = MainScope(),
                workoutTitle = { session ->
                    session.name
                        ?: store.state.value.snapshot.trainingDayName(session)
                        ?: getString(
                            if (session.isFreeWorkout) R.string.session_free_title
                            else R.string.session_generic_title
                        )
                },
            )

        val draftStore = ActiveWorkoutDraftStore(File(filesDir, "active-workout-draft.json"))
        sessionManager =
            ActiveWorkoutSessionManager(
                context = this,
                store = store,
                draftStore = draftStore,
                restNotification = { preferences.state.value.restNotification },
            )
    }

    /**
     * Before Android 13 the app language only reaches the default locale with the first activity.
     * The notification of a restored workout is built earlier than that.
     */
    private fun applyLanguageToDefaultLocale() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return
        preferences.state.value.language.languageTag?.let {
            Locale.setDefault(Locale.forLanguageTag(it))
        }
    }

    /**
     * The app language chosen in Settings. It may not be applied to the default locale this early.
     */
    private fun usesGerman(): Boolean =
        when (preferences.state.value.language) {
            AppLanguage.GERMAN -> true
            AppLanguage.ENGLISH -> false
            AppLanguage.SYSTEM -> AppFormatting.isGermanLocale()
        }
}
