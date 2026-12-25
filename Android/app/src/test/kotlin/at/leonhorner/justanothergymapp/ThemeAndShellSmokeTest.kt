package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.export.ExportFormat
import at.leonhorner.justanothergymapp.ui.AppTab
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class ThemeAndShellSmokeTest {
    @Test
    fun hasFiveTopLevelTabsMatchingIos() {
        assertEquals(5, AppTab.entries.size)
        assertEquals(
            listOf(
                AppTab.TRAINING,
                AppTab.PLANS,
                AppTab.STATISTICS,
                AppTab.EXERCISES,
                AppTab.SETTINGS,
            ),
            AppTab.entries,
        )
    }

    @Test
    fun matchesIosAccentAndExportFormatVersion() {
        assertEquals(1, ExportFormat.CURRENT_VERSION)
        assertEquals(0xFF0057D9.toInt(), (GymThemeTokens.AlphaBlueLight.value shr 32).toInt())
        assertEquals(0xFF4DA3FF.toInt(), (GymThemeTokens.AlphaBlueDark.value shr 32).toInt())
    }
}
