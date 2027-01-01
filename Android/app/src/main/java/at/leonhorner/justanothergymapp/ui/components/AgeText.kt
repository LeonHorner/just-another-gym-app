package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import at.leonhorner.justanothergymapp.R
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** "Today", "Yesterday" or the number of calendar days since [date]. */
@Composable
fun ageText(date: Instant, now: Instant): String {
    val zone = ZoneId.systemDefault()
    val days =
        ChronoUnit.DAYS.between(
                date.atZone(zone).toLocalDate(),
                now.atZone(zone).toLocalDate(),
            )
            .toInt()
    return when {
        days <= 0 -> stringResource(R.string.body_weight_today)
        days == 1 -> stringResource(R.string.body_weight_yesterday)
        else -> pluralStringResource(R.plurals.body_weight_days_ago, days, days)
    }
}
