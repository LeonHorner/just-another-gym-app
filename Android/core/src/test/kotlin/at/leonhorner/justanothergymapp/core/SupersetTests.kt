package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.SupersetMember
import at.leonhorner.justanothergymapp.core.model.gatheringSupersets
import at.leonhorner.justanothergymapp.core.model.linkingSuperset
import at.leonhorner.justanothergymapp.core.model.movingExercise
import at.leonhorner.justanothergymapp.core.model.removingSupersetMember
import at.leonhorner.justanothergymapp.core.model.splittingSupersetAfter
import at.leonhorner.justanothergymapp.core.model.stepTarget
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class SupersetTests {
    private data class Item(val name: Char, override val supersetGroup: Int?) :
        SupersetMember<Item> {
        override fun withSupersetGroup(group: Int?) = copy(supersetGroup = group)
    }

    /** "a b1 c1" is a solo exercise followed by two exercises of group 1. */
    private fun items(text: String) = text.split(" ").map { Item(it[0], it.drop(1).toIntOrNull()) }

    private fun List<Item>.text() = joinToString(" ") { "${it.name}${it.supersetGroup ?: ""}" }

    @Test
    fun aSupersetInTheMiddleTakesTheNextNumberAndTheCountContinues() {
        assertEquals(listOf("1", "2", "3A", "3B", "4"), items("a b c1 d1 e").supersetLabels())
    }

    @Test
    fun labelsIgnoreTheStoredGroupNumbers() {
        assertEquals(
            listOf("1A", "1B", "2", "3A", "3B", "3C"),
            items("a7 b7 c d2 e2 f2").supersetLabels(),
        )
    }

    @Test
    fun aGroupWithOneExerciseCountsAsSoloAndSeparatedPartnersShareANumber() {
        assertEquals(listOf("1", "2A", "3", "2B"), items("a5 b1 c d1").supersetLabels())
    }

    @Test
    fun linkingNeighborsKeepsTheOrder() {
        assertEquals("a b1 c1", items("a b c").linkingSuperset(1, 2).text())
        assertEquals("a b1 c1", items("a b c").linkingSuperset(2, 1).text())
    }

    @Test
    fun linkingADistantExerciseMovesItBehindTheSuperset() {
        assertEquals("a1 d1 b c", items("a b c d").linkingSuperset(0, 3).text())
        assertEquals("b c d1 a1", items("a b c d").linkingSuperset(3, 0).text())
    }

    @Test
    fun linkingJoinsWholeSupersets() {
        assertEquals("a1 b1 c1 d1", items("a1 b1 c2 d2").linkingSuperset(1, 2).text())
        assertEquals("a3 c3 d3 b", items("a b c3 d3").linkingSuperset(0, 3).text())
    }

    @Test
    fun splittingSeparatesExactlyTheTwoNeighbors() {
        assertEquals("a b", items("a1 b1").splittingSupersetAfter(0).text())
        assertEquals("a b2 c2", items("a1 b1 c1").splittingSupersetAfter(0).text())
        assertEquals("a1 b1 c2 d2", items("a1 b1 c1 d1").splittingSupersetAfter(1).text())
        assertEquals("a1 b1 c", items("a1 b1 c").splittingSupersetAfter(1).text())
    }

    @Test
    fun removingOneOfAPairUnlinksTheOther() {
        assertEquals("b c", items("a1 b1 c").removingSupersetMember(0).text())
        assertEquals("a1 c1", items("a1 b1 c1").removingSupersetMember(1).text())
    }

    @Test
    fun gatheringBringsPartnersTogetherAtTheFirstOne() {
        assertEquals("a1 c1 b d", items("a1 b c1 d").gatheringSupersets().text())
    }

    @Test
    fun movingTakesOnlyOneExerciseAndDissolvesLinksWithSomethingInBetween() {
        assertEquals("b c a", items("a1 b1 c").movingExercise(0, 2).text())
        assertEquals("a c b", items("a1 b1 c").movingExercise(2, 1).text())
        assertEquals("b1 a1 c", items("a1 b1 c").movingExercise(0, 1).text())
        assertEquals("c a1 b1", items("a1 b1 c").movingExercise(2, 0).text())
        assertEquals("a d b1 c1", items("a1 b1 c1 d").movingExercise(3, 1).text())
        assertEquals("a1 b1 e c2 d2", items("a1 b1 c1 d1 e").movingExercise(4, 2).text())
        assertEquals("b1 c1 d a", items("a1 b1 c1 d").movingExercise(0, 3).text())
        assertEquals("b c a d", items("a1 b1 c2 d2").movingExercise(0, 2).text())
        assertEquals("a b", items("a b").movingExercise(0, 5).text())
    }

    @Test
    fun oneStepSwapsLinkedExercisesAndPassesAWholeSuperset() {
        assertEquals(2, items("a b1 c1").stepTarget(0, later = true))
        assertEquals(0, items("a b1 c1").stepTarget(1, later = false))
        assertEquals(2, items("a b1 c1").stepTarget(1, later = true))
        assertEquals(0, items("a1 b1 c").stepTarget(2, later = false))
        assertEquals(3, items("a1 b1 c2 d2").stepTarget(1, later = true))
        assertNull(items("a1 b1").stepTarget(1, later = true))
        assertNull(items("a1 b1").stepTarget(0, later = false))
    }
}
