package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanChange.Kind
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanUpdate
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WorkoutLayoutEntry
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** Exercises are named by letters: "a3 b3/1" is a with 3 sets, then b with 3 sets in superset 1. */
class PlanUpdateTests {
    private val start = Instant.parse("2026-12-01T10:00:00Z")
    private val planRange = RepRange(6, 10)
    private val addedRange = RepRange(8, 12)

    private fun id(name: Char): UUID = UUID(0, name.code.toLong())

    private fun name(id: UUID) = id.leastSignificantBits.toInt().toChar()

    private fun day(text: String) = TrainingDay(
        id = UUID(1, 1),
        name = "Push",
        exercises = text.split(" ").map {
            PlanExercise(id(it[0]), it[1].digitToInt(), planRange, restSeconds = 120, supersetGroup = it.substringAfter('/', "").toIntOrNull(), note = "note ${it[0]}")
        },
    )

    /** "0a3" comes from plan position 0, "+x3" was added, a trailing "-" means that no working set was logged. */
    private fun workout(text: String) = text.split(" ").map {
        WorkoutLayoutEntry(
            planIndex = it[0].digitToIntOrNull(),
            exerciseId = id(it[1]),
            workingSets = it[2].digitToInt(),
            hasLoggedWorkingSet = !it.endsWith("-"),
            repRange = addedRange,
            restSeconds = 90,
            supersetGroup = it.removeSuffix("-").substringAfter('/', "").toIntOrNull(),
        )
    }

    private fun plan(day: TrainingDay) = Plan(
        name = "Plan",
        versions = listOf(PlanVersion(createdAt = start, days = listOf(day, TrainingDay(name = "Pull")))),
    )

    private fun detect(planned: String, trained: String): PlanUpdate? {
        val plan = plan(day(planned))
        return PlanUpdate.detect(plan.versions[0].id, plan.versions[0].days[0].id, workout(trained), listOf(plan))
    }

    private fun PlanUpdate.text(): List<String> = changes.map { change ->
        when (val kind = change.kind) {
            is Kind.Substituted -> "${name(kind.oldExerciseId)}>${name(kind.newExerciseId)}"
            is Kind.WorkingSets -> "${name(kind.exerciseId)} ${kind.old}>${kind.new}"
            is Kind.Added -> "+${name(kind.exercise.exerciseId)}${kind.exercise.sets}"
            is Kind.Removed -> "-${name(kind.exerciseId)}"
            is Kind.Order -> "order " + kind.exerciseIds.map(::name).joinToString("")
            is Kind.Supersets -> "supersets " + kind.groups.joinToString(",") { it.map(::name).joinToString("") }
        }
    }

    private fun TrainingDay.text() = exercises.joinToString(" ") { exercise ->
        "${name(exercise.exerciseId)}${exercise.sets}" + (exercise.supersetGroup?.let { "/$it" } ?: "")
    }

    private fun assertDetected(planned: String, trained: String, changes: List<String>, updated: String) {
        val update = detect(planned, trained)!!
        assertEquals(changes, update.text())
        assertEquals(updated, update.updatedDay(update.changes.map { it.id }.toSet()).text())
    }

    private fun assertAccepting(planned: String, trained: String, accepted: List<String>, updated: String) {
        val update = detect(planned, trained)!!
        val texts = update.text()
        assertEquals(accepted, texts.filter { it in accepted })
        assertEquals(updated, update.updatedDay(update.changes.map { it.id }.filter { texts[it] in accepted }.toSet()).text())
    }

    @Test
    fun aWorkoutThatFollowsThePlanHasNoUpdate() {
        assertNull(detect("a3 b3/1 c3/1", "0a3 1b3/1 2c3/1"))
    }

    @Test
    fun theStoredSupersetNumberDoesNotMatter() {
        assertNull(detect("a3/1 b3/1 c3", "0a3/7 1b3/7 2c3"))
    }

    @Test
    fun supersetsThatThePlanStoredApartAreNoDifference() {
        assertNull(detect("a3/1 b3 c3/1", "0a3/1 1c3/1 2b3"))
    }

    @Test
    fun exercisesThatWereNotTrainedAreNoDifference() {
        assertNull(detect("a3 b3", "0a3 1b2-"))
        assertNull(detect("a3 b3", "0a3 1x3-"))
        assertNull(detect("a3", "0a3 +x3-"))
        assertNull(detect("a3 b3", "0a3- +x3-"))
    }

    @Test
    fun anotherVariantForTheRemainingSetsIsNoDifference() {
        assertNull(detect("a3 b3", "0a1 0a2 1b3"))
        assertNull(detect("a3 b3", "0a1 0a2- 1b3"))
        assertNull(detect("a3/1 b3/1", "0a1 0a2/1 1b3/1"))
    }

    @Test
    fun aSubstituteThatWasNeverTrainedLeavesTheSetsOfTheOriginal() {
        assertNull(detect("a3 b3", "0a1 0x2- 1b3"))
        assertNull(detect("a3 b3", "0a3 0x1- 1b3"))
        assertNull(detect("a3 b3", "0a3 0a1- 1b3"))
    }

    @Test
    fun changedWorkingSets() {
        assertDetected("a3 b3", "0a4 1b2", listOf("a 3>4", "b 3>2"), "a4 b2")
    }

    @Test
    fun addedExerciseKeepsItsPlace() {
        assertDetected("a3 b3", "0a3 +x2 1b3", listOf("+x2"), "a3 x2 b3")
        assertDetected("a3 b3", "+x2 0a3 1b3", listOf("+x2"), "x2 a3 b3")
    }

    @Test
    fun removedExercise() {
        assertDetected("a3 b3 c3", "0a3 2c3", listOf("-b"), "a3 c3")
    }

    @Test
    fun removingAPartnerEndsTheSupersetWithoutAnOwnChange() {
        assertDetected("a3/1 b3/1 c3", "0a3 2c3", listOf("-b"), "a3 c3")
    }

    @Test
    fun substitutedExerciseKeepsTargetsOfThePlan() {
        assertDetected("a3 b3", "0x3 1b3", listOf("a>x"), "x3 b3")
        val update = detect("a3 b3", "0x3 1b3")!!
        val exercise = update.updatedDay(setOf(0)).exercises[0]
        assertEquals(PlanExercise(id('x'), 3, planRange, 120, null, "note a"), exercise)
    }

    @Test
    fun substitutingAfterAWarmUpReplacesTheExercise() {
        assertDetected("a3 b3", "0a0- 0x3 1b3", listOf("a>x"), "x3 b3")
    }

    @Test
    fun substitutingAfterLoggedSetsAddsTheOtherExercise() {
        assertDetected("a3 b3", "0a1 0x2 1b3", listOf("a 3>1", "+x2"), "a1 x2 b3")
    }

    @Test
    fun changedOrder() {
        assertDetected("a3 b3 c3", "2c3 0a3 1b3", listOf("order cab"), "c3 a3 b3")
    }

    @Test
    fun linkedAndSplitSupersets() {
        assertDetected("a3 b3 c3", "0a3 1b3/1 2c3/1", listOf("supersets bc"), "a3 b3/1 c3/1")
        assertDetected("a3 b3/1 c3/1", "0a3 1b3 2c3", listOf("supersets "), "a3 b3 c3")
        assertDetected("a3/1 b3/1 c3", "0a3 1b3/2 2c3/2", listOf("supersets bc"), "a3 b3/2 c3/2")
    }

    @Test
    fun severalChangesAtOnce() {
        assertDetected(
            "a3 b3 c3 d3",
            "2c4 0x3/1 +y2/1 3d3",
            listOf("c 3>4", "a>x", "+y2", "-b", "order cxd", "supersets xy"),
            "c4 x3/1 y2/1 d3",
        )
    }

    @Test
    fun aDayWithTheSameExerciseTwiceIsComparedByPosition() {
        assertDetected("a3 b3 a2", "0a3 1b3 2a4", listOf("a 2>4"), "a3 b3 a4")
    }

    @Test
    fun onlySelectedChangesAreTakenOver() {
        val planned = "a3 b3 c3 d3"
        val trained = "2c4 0x3/1 +y2/1 3d3"
        assertAccepting(planned, trained, listOf("a>x"), "x3 b3 c3 d3")
        assertAccepting(planned, trained, listOf("c 3>4", "+y2"), "a3 b3 y2 c4 d3")
        assertAccepting(planned, trained, listOf("order cxd"), "c3 a3 b3 d3")
        assertAccepting(planned, trained, listOf("-b"), "a3 c3 d3")
        assertAccepting(planned, trained, listOf("supersets xy"), "a3 b3 c3 d3")
    }

    @Test
    fun aSupersetWithoutTheNewOrderBringsItsExercisesTogether() {
        assertAccepting("a3 b3 c3", "0a3/1 2c3/1 1b3", listOf("supersets ac"), "a3/1 c3/1 b3")
    }

    @Test
    fun aKeptSupersetSurvivesADeclinedRemoval() {
        assertAccepting("a3/1 b3/1 c3", "0a4 2c3", listOf("a 3>4"), "a4/1 b3/1 c3")
    }

    @Test
    fun freeWorkoutsAndUnknownPlansHaveNoUpdate() {
        val plan = plan(day("a3"))
        val trained = workout("0a4")
        assertNull(PlanUpdate.detect(null, null, trained, listOf(plan)))
        assertNull(PlanUpdate.detect(UUID(9, 9), plan.versions[0].days[0].id, trained, listOf(plan)))
        assertNull(PlanUpdate.detect(plan.versions[0].id, UUID(9, 9), trained, listOf(plan)))
        assertNull(PlanUpdate.detect(plan.versions[0].id, plan.versions[0].days[0].id, workout("5a4"), listOf(plan)))
    }

    @Test
    fun aDayThatWasEditedDuringTheWorkoutHasNoUpdate() {
        val plan = plan(day("a3"))
        val edited = plan.copy(versions = plan.versions + PlanVersion(createdAt = start.plusSeconds(60), days = listOf(day("a5"))))
        assertNull(PlanUpdate.detect(plan.versions[0].id, plan.versions[0].days[0].id, workout("0a4"), listOf(edited)))
    }

    @Test
    fun theNewVersionKeepsTheOtherDaysAndIsBasedOnTheLatestVersion() {
        val day = day("a3")
        val plan = plan(day)
        val latest = PlanVersion(createdAt = start.plusSeconds(60), days = listOf(TrainingDay(name = "Legs"), day))
        val edited = plan.copy(versions = plan.versions + latest)
        val update = PlanUpdate.detect(plan.versions[0].id, day.id, workout("0a4"), listOf(edited))!!
        val now = start.plusSeconds(120)

        val version = update.newVersion(edited, setOf(0), createdAt = now, reason = "Updated")!!

        assertEquals(plan.id, update.planId)
        assertEquals(now, version.createdAt)
        assertEquals("Updated", version.reason)
        assertEquals(listOf(latest.days[0].id, day.id), version.days.map { it.id })
        assertEquals("a4", version.days[1].text())
    }

    @Test
    fun noVersionWithoutASelectionOrAfterTheDayChanged() {
        val plan = plan(day("a3"))
        val update = PlanUpdate.detect(plan.versions[0].id, plan.versions[0].days[0].id, workout("0a4"), listOf(plan))!!
        val edited = plan.copy(versions = plan.versions + PlanVersion(createdAt = start.plusSeconds(60), days = listOf(day("a5"))))

        assertNull(update.newVersion(plan, emptySet(), createdAt = start, reason = ""))
        assertNull(update.newVersion(edited, setOf(0), createdAt = start, reason = ""))
    }

    @Test
    fun aSupersetWithADeclinedExerciseChangesNothing() {
        val update = detect("a3 b3", "0a3/1 +x3/1 1b3")!!
        assertEquals(listOf("+x3", "supersets ax"), update.text())

        assertFalse(update.changesDay(setOf(1)))
        assertTrue(update.changesDay(setOf(0)))
    }
}
