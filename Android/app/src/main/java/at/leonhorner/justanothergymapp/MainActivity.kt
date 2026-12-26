package at.leonhorner.justanothergymapp

import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme

class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val app = application as GymApplication
        // Every change of the app or system language recreates the activity.
        app.store.localizeStandardExercises(
            useGerman = AppFormatting.isGermanLocale(resources.configuration.locales[0])
        )
        app.sessionManager.applyLanguageChange(
            freeWorkoutTitle = getString(R.string.home_free_short)
        )
        setContent {
            val prefState by app.preferences.state.collectAsState()
            val darkTheme =
                when (prefState.appearance) {
                    AppAppearance.SYSTEM -> isSystemInDarkTheme()
                    AppAppearance.LIGHT -> false
                    AppAppearance.DARK -> true
                }
            // The system bar icons follow the appearance chosen in the app, not only the system
            // setting.
            SideEffect {
                val barStyle =
                    SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT) { darkTheme }
                enableEdgeToEdge(statusBarStyle = barStyle, navigationBarStyle = barStyle)
            }
            JustAnotherGymAppTheme(darkTheme = darkTheme) {
                AppShell(
                    store = app.store,
                    preferences = app.preferences,
                    sessionManager = app.sessionManager,
                    health = app.health,
                )
            }
        }
    }

    override fun onResume() {
        super.onResume()
        val app = application as GymApplication
        app.sessionManager.onAppResumed()
        app.health.sync()
    }

    override fun onPause() {
        super.onPause()
        (application as GymApplication).sessionManager.onAppBackgrounded()
    }
}
