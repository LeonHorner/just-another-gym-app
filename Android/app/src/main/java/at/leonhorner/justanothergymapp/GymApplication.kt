package at.leonhorner.justanothergymapp

import android.app.Application
import android.content.Context
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.SharedPreferencesBackend

class GymApplication : Application() {
    lateinit var store: GymStore
        private set
    lateinit var preferences: AppPreferences
        private set

    override fun onCreate() {
        super.onCreate()
        val mediaStorage = LocalMediaStorage(filesDir)
        val localStorage = GymLocalStorage(filesDir)
        store = GymStore(storage = localStorage, mediaStorage = mediaStorage)

        val sharedPrefs = getSharedPreferences("gym_app_preferences", Context.MODE_PRIVATE)
        preferences = AppPreferences(
            backend = SharedPreferencesBackend(sharedPrefs),
            onApplyLocaleTag = { tag ->
                val list = if (tag == null) {
                    LocaleListCompat.getEmptyLocaleList()
                } else {
                    LocaleListCompat.forLanguageTags(tag)
                }
                AppCompatDelegate.setApplicationLocales(list)
            },
        )
    }
}
