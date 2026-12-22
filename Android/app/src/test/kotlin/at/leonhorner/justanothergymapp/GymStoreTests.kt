package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.File
import java.time.Instant

class GymStoreTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File): GymStore = GymStore(
        storage = GymLocalStorage(dir),
        mediaStorage = LocalMediaStorage(dir),
        now = { fixedNow },
    )

    @Test
    fun persistsGymsExercisesVariantsPlansAndSessionsAcrossReload(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        assertTrue(store.state.value.isEmptyFirstLaunch)

        store.setWeightUnit(WeightUnit.lb)
        store.setShowRIRColumn(true)
        val gym = store.addGym("Home Gym")!!
        val ex = store.saveExercise(Exercise(name = "Assisted Dip", primaryMuscles = listOf("Chest")))
        val mediaFile = store.mediaStorage.save(byteArrayOf(1, 2, 3), "jpg")
        val variant = store.saveVariant(
            Variant(
                exerciseId = ex.id,
                gymAvailability = GymAvailability.selectedGyms,
                gymIds = listOf(gym.id),
                equipment = "Dip Station",
                weightKind = WeightKind.assisted,
                baseWeight = 35.0,
            ),
            localMediaFilenames = listOf(mediaFile),
        )
        val plan = store.createPlan("Upper", PlanVersion(createdAt = fixedNow, days = listOf(TrainingDay(name = "Push"))))
        val session = WorkoutSession(startedAt = fixedNow, gymId = gym.id, durationSeconds = 1800)
        store.saveSession(session)

        val reloaded = makeStore(tempDir)
        assertFalse(reloaded.state.value.isEmptyFirstLaunch)
        assertEquals(WeightUnit.lb, reloaded.state.value.weightUnit)
        assertTrue(reloaded.state.value.showRIRColumn)
        assertEquals(gym.id, reloaded.state.value.lastSelectedGymId)
        assertEquals(plan.id, reloaded.state.value.activePlanId)
        assertEquals(35.0, reloaded.state.value.snapshot.variants.single().baseWeight)
        assertEquals(listOf(mediaFile), reloaded.state.value.localMediaByVariant[variant.id])
        assertEquals(1, reloaded.state.value.snapshot.sessions.size)

        // Delete gym unassigns variant and clears lastSelectedGymId
        reloaded.deleteGym(gym.id)
        assertNull(reloaded.state.value.lastSelectedGymId)
        assertTrue(reloaded.state.value.snapshot.variants.single().gymIds.isEmpty())
    }

    @Test
    fun starterLibraryDeduplicatesAndPlansFallbackOnDelete(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val addedFirst = store.importStarterExercises(useGerman = true)
        assertEquals(24, addedFirst)
        assertEquals(0, store.importStarterExercises(useGerman = true))

        val p1 = store.createPlan("Plan A", PlanVersion(createdAt = fixedNow))
        val p2 = store.createPlan("Plan B", PlanVersion(createdAt = fixedNow.plusSeconds(60)))
        assertEquals(p1.id, store.state.value.activePlanId)

        store.deletePlan(p1.id)
        assertEquals(p2.id, store.state.value.activePlanId)

        store.deleteAllPlans()
        assertNull(store.state.value.activePlanId)
        assertTrue(store.state.value.snapshot.plans.isEmpty())
    }

    @Test
    fun backupExportMergeAndFullDeleteCleanMediaAndIncrementResetCount(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val ex = store.saveExercise(Exercise(name = "Bench Press"))
        val mediaFile = store.mediaStorage.save(byteArrayOf(4, 5, 6), "jpg")
        store.saveVariant(Variant(exerciseId = ex.id, equipment = "Barbell"), listOf(mediaFile))
        val exported = store.exportBackupJson()

        val targetDir = File(tempDir, "target").apply { mkdirs() }
        val targetStore = makeStore(targetDir)
        val preview = BackupCodec.previewImport(exported, targetStore.state.value.snapshot)
        assertEquals(2, preview.totalAdditions)
        targetStore.mergeImportedSnapshot(preview.document.snapshot)
        assertEquals(1, targetStore.state.value.snapshot.exercises.size)

        store.deleteAllData()
        assertTrue(store.state.value.isEmptyFirstLaunch)
        assertTrue(store.state.value.snapshot.exercises.isEmpty())
        assertEquals(1, store.state.value.dataResetCount)
        assertNull(store.mediaStorage.fileFor(mediaFile))
    }

    @Test
    fun importWithoutActivePlanActivatesTheNewestPlanAndKeepsAnExistingChoice(@TempDir tempDir: File) {
        val old = Plan(name = "Old", versions = listOf(PlanVersion(createdAt = fixedNow.minusSeconds(60))))
        val new = Plan(name = "Upper", versions = listOf(PlanVersion(createdAt = fixedNow)))
        val store = makeStore(tempDir)

        store.mergeImportedSnapshot(GymDataSnapshot(plans = listOf(old, new)))
        assertEquals(new, store.state.value.activePlan)

        store.setActivePlan(old.id)
        store.mergeImportedSnapshot(GymDataSnapshot(plans = listOf(Plan(name = "Newer", versions = listOf(PlanVersion(createdAt = fixedNow.plusSeconds(60)))))))
        assertEquals(old, store.state.value.activePlan)
    }

    @Test
    fun skippedTrainingDayIsStoredWithItsPlanAndCanBeUndone(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val days = listOf(TrainingDay(name = "Push"), TrainingDay(name = "Pull"))
        val plan = store.createPlan("Split", PlanVersion(createdAt = fixedNow, days = days))
        val other = store.createPlan("Other", PlanVersion(createdAt = fixedNow, days = days))

        store.skipTrainingDay(days[0].id, plan.id)

        val reloaded = makeStore(tempDir)
        val (stored, untouched) = reloaded.state.value.snapshot.plans
        val skip = stored.skippedDays.single()
        assertEquals(days[0].id, skip.trainingDayId)
        assertEquals(fixedNow, skip.skippedAt)
        assertEquals("Pull", PlanCycle.status(stored, emptyList())?.nextDay?.name)
        assertEquals(other, untouched)
        assertTrue(reloaded.state.value.snapshot.sessions.isEmpty())

        reloaded.undoSkippedDay(skip.id, plan.id)
        assertEquals(plan, reloaded.state.value.snapshot.plans.first())
    }
}
