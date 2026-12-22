package at.leonhorner.justanothergymapp

import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme

class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val app = application as GymApplication
        setContent {
            val prefState by app.preferences.state.collectAsState()
            val darkTheme = when (prefState.appearance) {
                AppAppearance.SYSTEM -> isSystemInDarkTheme()
                AppAppearance.LIGHT -> false
                AppAppearance.DARK -> true
            }
            JustAnotherGymAppTheme(darkTheme = darkTheme) {
                AppShell(
                    store = app.store,
                    preferences = app.preferences,
                    sessionManager = app.sessionManager,
                )
            }
        }
    }

    override fun onResume() {
        super.onResume()
        (application as GymApplication).sessionManager.onAppResumed()
    }

    override fun onPause() {
        super.onPause()
        (application as GymApplication).sessionManager.onAppBackgrounded()
    }
}
