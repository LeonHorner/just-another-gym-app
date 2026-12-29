package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AttachmentDraft
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.data.PlanDraft
import at.leonhorner.justanothergymapp.data.VariantOption
import at.leonhorner.justanothergymapp.data.filter
import at.leonhorner.justanothergymapp.data.search
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PlanAndLibraryEditingTests {
    private val fixedNow = Instant.ofEpochSecond(1_800_000_000)

    private fun plan(vararg days: TrainingDay) =
        Plan(
            name = "Sample",
            versions =
                listOf(PlanVersion(createdAt = fixedNow, reason = "Start", days = days.toList())),
        )

    private fun PlanDraft.toDays() =
        toVersion(fixedNow, reasonFallback = "Changed", dayFallback = { "Day ${it + 1}" }).days

    @Test
    fun anUnchangedPlanKeepsEverythingAndHasNoUnsavedChanges() {
        val day =
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(
                            UUID.randomUUID(),
                            4,
                            RepRange(6, 8),
                            restSeconds = 120,
                            supersetGroup = 5,
                            note = "Slow",
                        )
                    ),
            )
        val plan = plan(day)

        val draft = PlanDraft.of(plan, "Day 1")

        assertEquals(PlanDraft.of(plan, "Day 1"), draft)
        assertEquals(listOf(day), draft.toDays())
    }

    @Test
    fun exercisesAreLinkedAndSeparatedWithTheirNeighbor() {
        val day =
            TrainingDay(
                name = "Legs",
                exercises = List(3) { PlanExercise(UUID.randomUUID(), 3, RepRange(8, 12)) },
            )
        val draft = PlanDraft.of(plan(day), "Day 1")

        val linked = draft.toggleSupersetWithNext(0, 1)

        assertEquals(listOf(null, 1, 1), linked.toDays()[0].exercises.map { it.supersetGroup })
        assertEquals(draft, linked.toggleSupersetWithNext(0, 1))
        assertEquals(
            listOf(null, null),
            linked.removeExercise(0, 2).toDays()[0].exercises.map { it.supersetGroup },
        )
    }

    @Test
    fun theDurationOfAPlanIsPartOfTheDraft() {
        val plan = plan(TrainingDay(name = "Push")).copy(durationCycles = 8)

        val draft = PlanDraft.of(plan, "Day 1")

        assertEquals(8, draft.durationCycles)
        assertNull(PlanDraft.of(null, "Day 1").durationCycles)
    }

    @Test
    fun onlyChangesOfTheVersionItselfNeedANewVersion() {
        val draft = PlanDraft.of(plan(TrainingDay(name = "Push")), "Day 1")

        assertEquals(false, draft.needsNewVersion(draft))
        assertEquals(false, draft.copy(durationCycles = 8).needsNewVersion(draft))
        assertEquals(
            true,
            draft.copy(durationCycles = 8, reason = "Shorter block").needsNewVersion(draft),
        )
    }

    @Test
    fun aDayWithoutANameKeepsItsExercises() {
        val day =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(UUID.randomUUID(), 3, RepRange(8, 12))),
            )

        val days = PlanDraft.of(plan(day), "Day 1").updateDay(0) { it.copy(name = " ") }.toDays()

        assertEquals("Day 1", days.single().name)
        assertEquals(day.exercises, days.single().exercises)
    }

    @Test
    fun repetitionsHaveToFormARange() {
        val day =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(UUID.randomUUID(), 3, RepRange(8, 12))),
            )
        val draft = PlanDraft.of(plan(day), "Day 1")

        assertTrue(draft.isValid)
        assertFalse(draft.updateExercise(0, 0) { it.copy(repMinText = "") }.isValid)
        assertFalse(draft.updateExercise(0, 0) { it.copy(repMinText = "0") }.isValid)
        assertFalse(draft.updateExercise(0, 0) { it.copy(repMaxText = "7") }.isValid)
        assertTrue(draft.updateExercise(0, 0) { it.copy(repMaxText = "8") }.isValid)
    }

    @Test
    fun daysAndExercisesAreReorderedAndRemoved() {
        val exercises = List(3) { PlanExercise(UUID.randomUUID(), 3, RepRange(8, 12)) }
        val draft =
            PlanDraft.of(
                plan(TrainingDay(name = "A", exercises = exercises), TrainingDay(name = "B")),
                "Day 1",
            )

        assertEquals(listOf("B", "A"), draft.moveDay(0, 1).toDays().map { it.name })
        assertEquals(draft, draft.moveDay(0, 2))
        assertEquals(
            listOf(exercises[0], exercises[2], exercises[1]),
            draft.moveExercise(0, 2, later = false).toDays()[0].exercises,
        )
        assertEquals(
            listOf(exercises[0], exercises[2]),
            draft.removeExercise(0, 1).toDays()[0].exercises,
        )
        assertEquals(listOf("B"), draft.removeDay(0).toDays().map { it.name })
    }

    @Test
    fun exercisesAreFoundByNameAndByMuscleInBothLanguages() {
        val row =
            Exercise(
                name = "Rudern",
                primaryMuscles = listOf("Back"),
                secondaryMuscles = listOf("Biceps"),
            )
        val thrust = Exercise(name = "Hip Thrust", primaryMuscles = listOf("Glutes"))
        fun find(query: String) = ExerciseSearch.filter(listOf(row, thrust), query, isGerman = true)

        assertEquals(listOf(thrust, row), find(" "))
        assertEquals(listOf(row), find("rud"))
        assertEquals(listOf(row), find("Rücken"))
        assertEquals(listOf(row), find("rucken"))
        assertEquals(listOf(row), find("bizeps"))
        assertEquals(listOf(thrust), find("gesäss"))
        assertEquals(listOf(thrust), find("glutes"))
        assertEquals(emptyList<Exercise>(), find("waden"))
    }

    @Test
    fun hyphensDoNotMatterInTheSearch() {
        fun finds(query: String, name: String) =
            ExerciseSearch.filter(listOf(Exercise(name = name)), query, isGerman = true)
                .isNotEmpty()

        for (query in listOf("sit ups", "sit-ups", "situps", "Sit–Ups", "sit-", "sit  up")) {
            assertTrue(finds(query, "Sit-ups"), query)
        }
        assertTrue(finds("pull-up", "Pull Up"))
        assertTrue(finds("pull-up", "Pullup"))
        assertFalse(finds("sit downs", "Sit-ups"))
        assertFalse(finds("prow", "Hip Row"))
    }

    @Test
    fun variantsAreFoundWithoutHyphens() {
        val option = VariantOption(UUID.randomUUID(), "Sit-ups", "Kurzhantel")

        for (query in listOf("sit ups", "situps kurz", "sit-ups")) {
            assertEquals(listOf(option), listOf(option).search(query), query)
        }
    }

    @Test
    fun importedMuscleGroupsStaySelectable() {
        assertEquals(
            MuscleCatalog.all + "Neck",
            MuscleCatalog.including(listOf("Chest", "Neck", "Neck")),
        )
    }

    @Test
    fun filtersOfferOnlyWhatOccursInTheOrderOfTheCatalog() {
        assertEquals(
            listOf("Chest", "Biceps", "Neck"),
            MuscleCatalog.filterOptions(listOf("Neck", "Biceps", "Chest", "Biceps")),
        )
        assertEquals(
            listOf("Machine", "Cable", "Sled"),
            EquipmentCatalog.filterOptions(
                listOf("Sled", "Kabelzug", "Machine (Hall 2)", "Machine")
            ),
        )
    }

    @Test
    fun aFilterNamesTheFirstValueAndCountsTheOthers() {
        assertEquals("Equipment", AppFormatting.filterTitle(emptyList(), "Equipment"))
        assertEquals("Cable", AppFormatting.filterTitle(listOf("Cable"), "Equipment"))
        assertEquals(
            "Cable +2",
            AppFormatting.filterTitle(listOf("Cable", "Machine", "Sled"), "Equipment"),
        )
    }

    @Test
    fun anExerciseIsListedWithItsMusclesAndEquipment() {
        val fly = Exercise(name = "Butterfly", primaryMuscles = listOf("Chest"))
        val variants =
            listOf("Machine", "Machine (Hall 2)", "Dumbbell").map {
                Variant(exerciseId = fly.id, equipment = it)
            } + Variant(exerciseId = UUID.randomUUID(), equipment = "Barbell")

        fun details(exercise: Exercise) =
            AppFormatting.exerciseDetails(exercise, variants, isGerman = true)

        assertEquals("Brust · Kurzhantel, Maschine", details(fly))
        assertEquals("", details(Exercise(name = "Stretching")))
    }

    @Test
    fun attachmentsAreDeletedOnlyAfterSavingOrDiscarding() {
        val draft =
            AttachmentDraft(listOf("old.jpg", "kept.jpg"))
                .remove("old.jpg")
                .add("new.jpg")
                .add("mistake.jpg")
                .remove("mistake.jpg")

        assertEquals(listOf("kept.jpg", "new.jpg"), draft.current)
        assertTrue(draft.hasChanges)
        assertEquals(listOf("old.jpg", "mistake.jpg"), draft.obsoleteAfterSaving)
        assertEquals(listOf("new.jpg", "mistake.jpg"), draft.obsoleteAfterDiscarding)
    }
}
