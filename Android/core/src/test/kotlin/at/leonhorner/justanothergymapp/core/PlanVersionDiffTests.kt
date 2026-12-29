package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanDayDiff
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanExerciseDiff
import at.leonhorner.justanothergymapp.core.model.PlanFieldChange
import at.leonhorner.justanothergymapp.core.model.PlanMove
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.changesSince
import at.leonhorner.justanothergymapp.core.model.history
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

/** Exercises are named by letters: "a3 b3/1" is a with 3 sets, then b with 3 sets in superset 1. */
class PlanVersionDiffTests {
    private val start = Instant.parse("2027-01-15T08:00:00Z")

    private fun id(name: Char): UUID = UUID(0, name.code.toLong())

    private fun name(id: UUID) = id.leastSignificantBits.toInt().toChar()

    private fun exercises(text: String) =
        text
            .split(" ")
            .filter { it.isNotEmpty() }
            .map {
                PlanExercise(
                    exerciseId = id(it[0]),
                    sets = it[1].digitToInt(),
                    repRange = RepRange.HYPERTROPHY,
                    restSeconds = 90,
                    supersetGroup = it.substringAfter('/', "").toIntOrNull(),
                )
            }

    private fun day(name: String, text: String = "a3", id: UUID = id(name[0])) =
        TrainingDay(id, name, exercises(text))

    private fun version(vararg days: TrainingDay, after: Long = 0) =
        PlanVersion(createdAt = start.plusSeconds(after), days = days.toList())

    private fun diff(old: List<TrainingDay>, new: List<TrainingDay>) =
        version(*new.toTypedArray()).changesSince(version(*old.toTypedArray()))

    private fun dayChanges(old: List<PlanExercise>, new: List<PlanExercise>) =
        diff(
                listOf(TrainingDay(id('P'), "Push", old)),
                listOf(TrainingDay(id('P'), "Push", new)),
            )
            .firstOrNull() as PlanDayDiff.Changed?

    /** "+d3" added, "-b" removed, "b>c" replaced, "a 3>4" sets, "a @1>3" moved. */
    private fun describe(changes: PlanDayDiff.Changed?) =
        changes?.exercises.orEmpty().map { change ->
            when (change) {
                is PlanExerciseDiff.Added ->
                    "+${name(change.exercise.exerciseId)}${change.exercise.sets}"
                is PlanExerciseDiff.Removed -> "-${name(change.exercise.exerciseId)}"
                is PlanExerciseDiff.Changed ->
                    change.replacedExerciseId?.let { "${name(it)}>" }.orEmpty() +
                        name(change.exerciseId) +
                        change.fields.filterIsInstance<PlanFieldChange.WorkingSets>().joinToString(
                            ""
                        ) {
                            " ${it.old}>${it.new}"
                        } +
                        change.move?.let { " @${it.old}>${it.new}" }.orEmpty()
            }
        }

    @Test
    fun `reports added, removed, replaced, moved and changed exercises`() {
        listOf(
                Triple("a3 b3", "a3 b3 c4", listOf("+c4")),
                Triple("a3 b3 c3", "a3 c3", listOf("-b")),
                // The next exercises only move up or down because of the change, so they are not
                // reported.
                Triple("a3 b3", "c3 a3 b3", listOf("+c3")),
                Triple("a3 b3 c3", "a3 d3 c3", listOf("b>d")),
                Triple("a3 b3 c3", "a3 d4 c3", listOf("b>d 3>4")),
                // Without exactly one candidate per place it is unknown what replaced what.
                Triple("a3 b3", "a3 c3 d3", listOf("+c3", "+d3", "-b")),
                Triple("a3 b3 c3", "b3 c3 d3", listOf("+d3", "-a")),
                Triple("a3 b3", "a3 b4", listOf("b 3>4")),
                Triple("a3 b3 c3 d3", "d3 a3 b3 c3", listOf("d @4>1")),
                Triple("a3 b3 c3 d3", "b3 c3 d3 a3", listOf("a @1>4")),
                Triple("a3 b3 c3", "c3 b3 a3", listOf("c @3>1", "a @1>3")),
                Triple("a3 b3 c3", "c4 a3 b3", listOf("c 3>4 @3>1")),
                // The same exercise twice on a day is matched in its order.
                Triple("a3 b3 a4", "a3 b3 a5", listOf("a 4>5")),
                Triple("a3 a4", "a3", listOf("-a")),
                Triple("", "a3", listOf("+a3")),
                Triple("a3", "", listOf("-a")),
            )
            .forEach { (old, new, expected) ->
                assertEquals(
                    expected,
                    describe(dayChanges(exercises(old), exercises(new))),
                    "$old -> $new",
                )
            }
    }

    @Test
    fun `lists every changed setting with its old and new value`() {
        val old = PlanExercise(id('a'), sets = 3, repRange = RepRange.HYPERTROPHY)
        val new =
            PlanExercise(
                id('a'),
                sets = 4,
                repRange = RepRange.STRENGTH,
                restSeconds = 120,
                note = "Slow",
                warmUpSets = 2,
            )

        assertEquals(
            listOf(
                PlanExerciseDiff.Changed(
                    id('a'),
                    fields =
                        listOf(
                            PlanFieldChange.WarmUpSets(0, 2),
                            PlanFieldChange.WorkingSets(3, 4),
                            PlanFieldChange.Reps(RepRange.HYPERTROPHY, RepRange.STRENGTH),
                            PlanFieldChange.Rest(null, 120),
                            PlanFieldChange.Note(null, "Slow"),
                        ),
                )
            ),
            dayChanges(listOf(old), listOf(new))?.exercises,
        )
    }

    @Test
    fun `an empty note is no note`() {
        val old = exercises("a3")

        assertEquals(null, dayChanges(old, old.map { it.copy(note = " ") }))
    }

    @Test
    fun `reports the supersets only when their members changed`() {
        listOf(
                Triple("a3 b3 c3", "a3/1 b3/1 c3", listOf("ab")),
                Triple("a3/1 b3/1 c3", "a3 b3 c3", emptyList()),
                Triple("a3/1 b3/1 c3", "a3/1 b3/1 c3/1", listOf("abc")),
                Triple("a3/1 b3/1 c3", "a3/2 b3/2 c3", null),
                Triple("a3 b3", "a3/1 b3", null),
                // Removing an exercise or replacing it already explains the change.
                Triple("a3/1 b3/1 c3", "a3 c3", null),
                Triple("a3/1 b3/1", "a3/1 d3/1", null),
                Triple("a3/1 b3/1", "a3/1 b3/1 c3/1", listOf("abc")),
            )
            .forEach { (old, new, expected) ->
                val supersets = dayChanges(exercises(old), exercises(new))?.supersets

                assertEquals(
                    expected,
                    supersets?.map { group -> group.joinToString("") { name(it).toString() } },
                    "$old -> $new",
                )
            }
    }

    @Test
    fun `identical days are no change`() {
        val days = listOf(day("Push"), day("Legs"))

        assertEquals(emptyList<PlanDayDiff>(), diff(days, days))
    }

    @Test
    fun `reports added days in their place and removed days last`() {
        assertEquals(
            listOf(
                PlanDayDiff.Added(day("Arms")),
                PlanDayDiff.Changed(
                    "Legs",
                    exercises =
                        listOf(
                            PlanExerciseDiff.Changed(
                                id('a'),
                                fields = listOf(PlanFieldChange.WorkingSets(3, 4)),
                            )
                        ),
                ),
                PlanDayDiff.Removed(day("Push")),
            ),
            diff(listOf(day("Push"), day("Legs")), listOf(day("Arms"), day("Legs", "a4"))),
        )
    }

    @Test
    fun `a day with the same id and another name is renamed`() {
        assertEquals(
            listOf(PlanDayDiff.Changed("Chest", oldName = "Push")),
            diff(listOf(day("Push")), listOf(day("Chest", id = id('P')))),
        )
    }

    @Test
    fun `only the day that was moved is reported as moved`() {
        assertEquals(
            listOf(PlanDayDiff.Changed("Arms", move = PlanMove(3, 1))),
            diff(
                listOf(day("Push"), day("Legs"), day("Arms")),
                listOf(day("Arms"), day("Push"), day("Legs")),
            ),
        )
    }

    @Test
    fun `days with new ids, as in an AI proposal, are matched by their name in order`() {
        val old = listOf(day("Upper", "a3", id('1')), day("Upper", "b3", id('2')))
        val new = listOf(day(" Upper ", "a3", id('3')), day("Upper", "b3", id('4')))

        assertEquals(emptyList<PlanDayDiff>(), diff(old, new))
    }

    @Test
    fun `a day keeps its id match although another day now has its old name`() {
        val old = listOf(day("Push", "a3", id('1')))
        val new = listOf(day("Push", "b3", id('2')), day("Chest", "a3", id('1')))

        assertEquals(
            listOf(PlanDayDiff.Added(new[0]), PlanDayDiff.Changed("Chest", oldName = "Push")),
            diff(old, new),
        )
    }

    @Test
    fun `the history starts with the newest version and compares each with the one before`() {
        val first = version(day("Push"))
        val second = version(day("Push"), day("Legs"), after = 60)
        val third = version(day("Push"), day("Legs"), after = 120)

        val history = Plan(name = "Plan", versions = listOf(second, first, third)).history

        assertEquals(listOf(third, second, first), history.map { it.version })
        assertEquals(listOf(3, 2, 1), history.map { it.number })
        assertEquals(
            listOf(emptyList(), listOf(PlanDayDiff.Added(day("Legs"))), null),
            history.map { it.changes },
        )
    }

    @Test
    fun `versions with the same time keep their stored order`() {
        val first = version(day("Push"))
        val second = version(day("Legs"))

        assertEquals(
            listOf(second, first),
            Plan(name = "Plan", versions = listOf(first, second)).history.map { it.version },
        )
    }
}
