package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.BodyWeightForm
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.Locale
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

class BodyWeightFormTests {
    private val now = Instant.parse("2026-12-24T08:00:00Z")
    private val latest = BodyWeightEntry(measuredAt = now.minusSeconds(86_400), weight = 78.2)
    private lateinit var locale: Locale

    @BeforeEach
    fun useEnglishNumbers() {
        locale = Locale.getDefault()
        Locale.setDefault(Locale.US)
    }

    @AfterEach fun restoreLocale() = Locale.setDefault(locale)

    @Test
    fun aNewEntryStartsWithTheLatestWeightAndTheCurrentTime() {
        val entry = BodyWeightForm.start(null, latest, WeightUnit.kg, now).entry()!!
        assertEquals(78.2, entry.weight)
        assertEquals(now, entry.measuredAt)
        assertNotEquals(latest.id, entry.id)
    }

    @Test
    fun withoutAnEntryTheWeightHasToBeEntered() {
        val form = BodyWeightForm.start(null, null, WeightUnit.kg, now)
        assertEquals("", form.weightText)
        assertNull(form.entry())
        assertEquals(80.5, form.copy(weightText = "80,5").entry()?.weight)
    }

    @Test
    fun implausibleWeightsAreNotSaved() {
        val form = BodyWeightForm.start(null, null, WeightUnit.kg, now)
        assertNull(form.copy(weightText = "19.9").entry())
        assertNull(form.copy(weightText = "500.1").entry())
        assertNull(form.copy(weightText = "7.8.2").entry())
    }

    @Test
    fun editingInPoundsKeepsTheExactWeightUntilTheNumberChanges() {
        val form = BodyWeightForm.start(latest, null, WeightUnit.lb, now)
        assertEquals("172.4", form.weightText)
        assertEquals(latest, form.entry())
        assertEquals(172.6 * 0.45359237, form.moved(1).entry()!!.weight, 1e-9)
    }

    @Test
    fun withoutAWeightTheFirstStepShowsAUsualOne() {
        val kilograms = BodyWeightForm.start(null, null, WeightUnit.kg, now)
        assertEquals("70", kilograms.moved(1).weightText)
        assertEquals("70", kilograms.moved(-1).weightText)
        assertEquals(
            "150",
            BodyWeightForm.start(null, null, WeightUnit.lb, now).moved(1).weightText,
        )
    }

    @Test
    fun stepsDoNotAccumulateRoundingErrors() {
        val form =
            (1..10).fold(BodyWeightForm.start(null, latest, WeightUnit.kg, now)) { form, _ ->
                form.moved(-1)
            }
        assertEquals("77.2", form.weightText)
    }

    @Test
    fun anotherDayKeepsTheTimeOfDayButIsNeverInTheFuture() {
        val form = BodyWeightForm.start(null, latest, WeightUnit.kg, now)
        val moved = form.on(LocalDate.of(2026, 12, 20), now, ZoneOffset.UTC)
        assertEquals(Instant.parse("2026-12-20T08:00:00Z"), moved.measuredAt)

        val earlier = now.minusSeconds(3600)
        assertEquals(
            earlier,
            moved.on(LocalDate.of(2026, 12, 24), earlier, ZoneOffset.UTC).measuredAt,
        )
    }

    @Test
    fun changesShowTheirSignAndOneDecimal() {
        assertEquals("−1.4 kg", AppFormatting.formatWeightChange(78.2 - 79.6, WeightUnit.kg))
        assertEquals("+2.2 lb", AppFormatting.formatWeightChange(1.0, WeightUnit.lb))
        assertEquals("±0 kg", AppFormatting.formatWeightChange(0.04, WeightUnit.kg))
        assertEquals("+9.3 kg", AppFormatting.formatWeightChange(9.25, WeightUnit.kg))
        assertEquals("−9.3 kg", AppFormatting.formatWeightChange(-9.25, WeightUnit.kg))
    }
}
