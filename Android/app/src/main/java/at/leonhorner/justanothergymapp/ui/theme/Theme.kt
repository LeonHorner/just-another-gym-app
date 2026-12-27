package at.leonhorner.justanothergymapp.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Exact 1:1 visual identity tokens matching iOS `AccentColor` and `AppTheme` (WCAG 2.2 AA >= 4.5:1
 * contrast in Light and Dark modes).
 */
object GymThemeTokens {
    val AlphaBlueLight = Color(0xFF0057D9)
    val AlphaBlueDark = Color(0xFF4DA3FF)

    val CompletedRowLight = Color(0xFFDEF5E3)
    val CompletedTextLight = Color(0xFF145C29)
    val CompletedRowDark = Color(0xFF144021)
    val CompletedTextDark = Color(0xFF8AE8A1)

    /**
     * Solid green behind white text (>= 6:1) for a running rest, logged sets and a finished
     * workout.
     */
    val SolidGreen = Color(0xFF126B2E)

    val WarningBgLight = Color(0xFFFFF2D6)
    val WarningTextLight = Color(0xFF734705)
    val WarningBgDark = Color(0xFF47330D)
    val WarningTextDark = Color(0xFFFAC761)

    /** Colors of the figure with the trained muscles. Primary muscles use the accent color. */
    val MuscleSecondaryLight = Color(0xFF8FBCF7)
    val MuscleSecondaryDark = Color(0xFF2F5F9C)
    val MuscleIdleLight = Color(0xFFCDD1D9)
    val MuscleIdleDark = Color(0xFF4A4D54)
    val MuscleBodyLight = Color(0xFFE6E8EC)
    val MuscleBodyDark = Color(0xFF2F3136)
}

// Every role is set, because Material 3 fills missing roles with its purple baseline palette.
private val LightColors =
    lightColorScheme(
        primary = GymThemeTokens.AlphaBlueLight,
        onPrimary = Color.White,
        primaryContainer = Color(0xFFD9E6FF),
        onPrimaryContainer = Color(0xFF001B47),
        inversePrimary = GymThemeTokens.AlphaBlueDark,
        secondary = Color(0xFF3E5B88),
        onSecondary = Color.White,
        secondaryContainer = Color(0xFFD9E6FF),
        onSecondaryContainer = Color(0xFF00337F),
        tertiary = GymThemeTokens.CompletedTextLight,
        onTertiary = Color.White,
        tertiaryContainer = GymThemeTokens.CompletedRowLight,
        onTertiaryContainer = GymThemeTokens.CompletedTextLight,
        background = Color(0xFFF2F3F8),
        onBackground = Color(0xFF111318),
        surface = Color.White,
        onSurface = Color(0xFF111318),
        surfaceVariant = Color(0xFFE8EAF0),
        onSurfaceVariant = Color(0xFF494E5A),
        surfaceTint = GymThemeTokens.AlphaBlueLight,
        inverseSurface = Color(0xFF2D3038),
        inverseOnSurface = Color(0xFFF2F3F8),
        error = Color(0xFFB3261E),
        onError = Color.White,
        errorContainer = Color(0xFFFCDEDC),
        onErrorContainer = Color(0xFF5F1410),
        outline = Color(0xFF7C818C),
        outlineVariant = Color(0xFFDEE0E7),
        surfaceBright = Color.White,
        surfaceDim = Color(0xFFDCDEE5),
        surfaceContainerLowest = Color.White,
        surfaceContainerLow = Color(0xFFF8F9FC),
        surfaceContainer = Color.White,
        surfaceContainerHigh = Color.White,
        surfaceContainerHighest = Color(0xFFE8EAF0),
    )

private val DarkColors =
    darkColorScheme(
        primary = GymThemeTokens.AlphaBlueDark,
        onPrimary = Color(0xFF001B47),
        primaryContainer = Color(0xFF0A397A),
        onPrimaryContainer = Color(0xFFD9E6FF),
        inversePrimary = GymThemeTokens.AlphaBlueLight,
        secondary = Color(0xFFA8C4F0),
        onSecondary = Color(0xFF0D284D),
        secondaryContainer = Color(0xFF0A397A),
        onSecondaryContainer = Color(0xFFD9E6FF),
        tertiary = GymThemeTokens.CompletedTextDark,
        onTertiary = Color(0xFF06210E),
        tertiaryContainer = GymThemeTokens.CompletedRowDark,
        onTertiaryContainer = GymThemeTokens.CompletedTextDark,
        background = Color(0xFF000000),
        onBackground = Color(0xFFF2F2F7),
        surface = Color(0xFF1A1B1F),
        onSurface = Color(0xFFF2F2F7),
        surfaceVariant = Color(0xFF2B2D33),
        onSurfaceVariant = Color(0xFFB5B8C2),
        surfaceTint = GymThemeTokens.AlphaBlueDark,
        inverseSurface = Color(0xFFE6E7EC),
        inverseOnSurface = Color(0xFF1A1B1F),
        error = Color(0xFFFFB4AB),
        onError = Color(0xFF690005),
        errorContainer = Color(0xFF6B1B16),
        onErrorContainer = Color(0xFFFFDAD6),
        outline = Color(0xFF868A95),
        outlineVariant = Color(0xFF34363D),
        surfaceBright = Color(0xFF34363D),
        surfaceDim = Color(0xFF000000),
        surfaceContainerLowest = Color(0xFF000000),
        surfaceContainerLow = Color(0xFF141519),
        surfaceContainer = Color(0xFF141519),
        surfaceContainerHigh = Color(0xFF24262B),
        surfaceContainerHighest = Color(0xFF34363D),
    )

private val GymTypography =
    Typography().run {
        copy(
            headlineLarge =
                headlineLarge.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.5).sp),
            headlineMedium =
                headlineMedium.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.4).sp),
            headlineSmall =
                headlineSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.3).sp),
            titleLarge = titleLarge.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.2).sp),
            titleMedium = titleMedium.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.sp),
            titleSmall = titleSmall.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.sp),
            bodyLarge = bodyLarge.copy(letterSpacing = 0.sp),
            bodyMedium = bodyMedium.copy(letterSpacing = 0.sp),
            bodySmall = bodySmall.copy(fontSize = 13.sp, lineHeight = 18.sp, letterSpacing = 0.sp),
            labelLarge = labelLarge.copy(fontWeight = FontWeight.SemiBold),
        )
    }

private val GymShapes =
    Shapes(
        extraSmall = RoundedCornerShape(12.dp),
        small = RoundedCornerShape(12.dp),
        medium = RoundedCornerShape(16.dp),
        large = RoundedCornerShape(22.dp),
        extraLarge = RoundedCornerShape(28.dp),
    )

@Composable
fun JustAnotherGymAppTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    MaterialTheme(
        colorScheme = if (darkTheme) DarkColors else LightColors,
        typography = GymTypography,
        shapes = GymShapes,
        content = content,
    )
}
