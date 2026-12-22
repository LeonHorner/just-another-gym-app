package at.leonhorner.justanothergymapp.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/**
 * Exact 1:1 visual identity tokens matching iOS `AccentColor` and `AppTheme`
 * (WCAG 2.2 AA >= 4.5:1 contrast in Light and Dark modes).
 */
object GymThemeTokens {
    val AlphaBlueLight = Color(0xFF0057D9)
    val AlphaBlueDark = Color(0xFF4DA3FF)

    val CompletedRowLight = Color(0xFFDEF5E3)
    val CompletedTextLight = Color(0xFF145C29)
    val CompletedRowDark = Color(0xFF144021)
    val CompletedTextDark = Color(0xFF8AE8A1)

    /** Solid green behind white text (>= 6:1) for a finished rest and a finished workout. */
    val FinishedBackground = Color(0xFF126B2E)

    val WarningBgLight = Color(0xFFFFF2D6)
    val WarningTextLight = Color(0xFF734705)
    val WarningBgDark = Color(0xFF47330D)
    val WarningTextDark = Color(0xFFFAC761)
}

private val LightColors = lightColorScheme(
    primary = GymThemeTokens.AlphaBlueLight,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFD9E6FF),
    onPrimaryContainer = Color(0xFF001B47),
    secondary = Color(0xFF3E5B88),
    onSecondary = Color.White,
    background = Color(0xFFF2F2F7),
    onBackground = Color(0xFF111318),
    surface = Color.White,
    onSurface = Color(0xFF111318),
    surfaceVariant = Color(0xFFE5E5EA),
    onSurfaceVariant = Color(0xFF494E5A),
    surfaceContainerLow = Color(0xFFF7F7FA),
    surfaceContainer = Color.White,
    surfaceContainerHigh = Color(0xFFECECF2),
    outline = Color(0xFFC7C7CC),
    inversePrimary = GymThemeTokens.AlphaBlueDark,
)

private val DarkColors = darkColorScheme(
    primary = GymThemeTokens.AlphaBlueDark,
    onPrimary = Color(0xFF001B47),
    primaryContainer = Color(0xFF0A397A),
    onPrimaryContainer = Color(0xFFD9E6FF),
    secondary = Color(0xFFA8C4F0),
    onSecondary = Color(0xFF0D284D),
    background = Color(0xFF000000),
    onBackground = Color(0xFFF2F2F7),
    surface = Color(0xFF1C1C1E),
    onSurface = Color(0xFFF2F2F7),
    surfaceVariant = Color(0xFF2C2C2E),
    onSurfaceVariant = Color(0xFFB5B8C2),
    surfaceContainerLow = Color(0xFF141416),
    surfaceContainer = Color(0xFF1C1C1E),
    surfaceContainerHigh = Color(0xFF2C2C2E),
    outline = Color(0xFF48484A),
    inversePrimary = GymThemeTokens.AlphaBlueLight,
)

@Composable
fun JustAnotherGymAppTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    val colorScheme = if (darkTheme) DarkColors else LightColors
    MaterialTheme(
        colorScheme = colorScheme,
        content = content,
    )
}
