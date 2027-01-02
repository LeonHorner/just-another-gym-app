package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.Plate
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.StandardExerciseCatalog
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.assigningPlateSet
import at.leonhorner.justanothergymapp.core.model.plateSetFor
import at.leonhorner.justanothergymapp.core.model.savingPlateSet
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.data.AttachmentDraft
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.WorkoutColumn
import java.io.File
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

class GymStoreTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File): GymStore =
        GymStore(
            storage = GymLocalStorage(dir),
            mediaStorage = LocalMediaStorage(dir),
            now = { fixedNow },
        )

    @Test
    fun anIdThatAnImportedSnapshotContainsTwiceIsStoredOnceWithItsFirstEntry(
        @TempDir tempDir: File
    ) {
        val store = makeStore(tempDir)
        val exercise = Exercise(name = "First exercise")
        val session = WorkoutSession(startedAt = fixedNow)

        store.mergeImportedSnapshot(
            GymDataSnapshot(
                exercises = listOf(exercise, exercise.copy(name = "Second exercise")),
                sessions = listOf(session, session.copy(durationSeconds = 60)),
            )
        )

        val merged = store.state.value.snapshot
        assertEquals(listOf("First exercise"), merged.exercises.map { it.name })
        assertEquals(listOf<Int?>(null), merged.sessions.map { it.durationSeconds })
    }

    @Test
    fun anImportAddsEntriesWithANewIdAndKeepsTheExistingOnesUnchanged(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val gym = store.addGym("Renamed")!!
        val exercise = Exercise(name = "Chest Press")
        store.saveExercise(exercise)
        val weight = BodyWeightEntry(measuredAt = fixedNow, weight = 70.0)
        store.saveBodyWeight(weight)
        val newExercise = Exercise(name = "Chest Press")
        val newWeight = BodyWeightEntry(measuredAt = fixedNow.minusSeconds(86_400), weight = 78.5)

        store.mergeImportedSnapshot(
            GymDataSnapshot(
                weightUnit = WeightUnit.lb,
                gyms = listOf(gym.copy(name = "Old name")),
                exercises = listOf(newExercise),
                bodyWeights = listOf(weight.copy(weight = 78.0), newWeight),
            )
        )

        val merged = store.state.value.snapshot
        assertEquals(listOf("Renamed"), merged.gyms.map { it.name })
        assertEquals(setOf(exercise.id, newExercise.id), merged.exercises.map { it.id }.toSet())
        assertEquals(listOf(newWeight, weight), merged.bodyWeights)
        assertEquals(WeightUnit.lb, merged.weightUnit)
    }

    @Test
    fun plateSetsPersistAreRestoredFromABackupAndFollowTheirVariant(
        @TempDir tempDir: File,
        @TempDir otherDir: File,
    ) {
        val store = makeStore(tempDir)
        val gym = store.addGym("North")!!
        val exercise = store.saveExercise(Exercise(name = "Leg Press"))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    equipment = "Plate Machine",
                    baseWeight = 40.0,
                    plateLoading = PlateLoading.perSide,
                )
            )
        val rack = PlateSet(name = "Rack", plates = listOf(Plate(20.0), Plate(2.5)))
        val heavy = PlateSet(name = "Heavy", plates = listOf(Plate(50.0, count = 6)))
        store.updateGym(gym.id) {
            it.savingPlateSet(rack).savingPlateSet(heavy).assigningPlateSet(heavy.id, variant.id)
        }

        val reloaded = makeStore(tempDir)
        val saved = reloaded.state.value.snapshot.gyms.single()
        assertEquals(listOf(rack, heavy), saved.plateSets)
        assertEquals(rack.id, saved.defaultPlateSetId)
        assertEquals(heavy, saved.plateSetFor(variant.id))
        assertEquals(
            PlateLoading.perSide,
            reloaded.state.value.snapshot.variants.single().plateLoading,
        )

        val restored = makeStore(otherDir)
        restored.mergeImportedSnapshot(
            restored.previewBackup(reloaded.exportBackupJson()).document.snapshot
        )
        assertEquals(listOf(saved), restored.state.value.snapshot.gyms)

        restored.deleteVariant(variant.id)
        assertTrue(restored.state.value.snapshot.gyms.single().plateSetAssignments.isEmpty())
    }

    @Test
    fun theRIRSwitchOfOlderVersionsBecomesTheChosenColumn(@TempDir tempDir: File) {
        val metaFile = File(tempDir, "gym-meta-v1.json")
        fun columnFor(meta: String): WorkoutColumn {
            metaFile.writeText(meta)
            return makeStore(tempDir).state.value.workoutColumn
        }

        assertEquals(WorkoutColumn.Rir, columnFor("""{"version":1,"showRIRColumn":true}"""))
        assertEquals(WorkoutColumn.None, columnFor("""{"version":1,"showRIRColumn":false}"""))
        assertEquals(WorkoutColumn.None, columnFor("""{"version":1}"""))
    }

    @Test
    fun turningTheColumnOffIsKeptAfterTheRIRSwitchWasOn(@TempDir tempDir: File) {
        File(tempDir, "gym-meta-v1.json").writeText("""{"version":1,"showRIRColumn":true}""")

        makeStore(tempDir).setWorkoutColumn(WorkoutColumn.None)

        assertEquals(WorkoutColumn.None, makeStore(tempDir).state.value.workoutColumn)
    }

    @Test
    fun persistsGymsExercisesVariantsPlansAndSessionsAcrossReload(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        assertTrue(store.state.value.isEmptyFirstLaunch)

        store.setWeightUnit(WeightUnit.lb)
        store.setWorkoutColumn(WorkoutColumn.TenRM)
        val gym = store.addGym("Home Gym")!!
        val ex =
            store.saveExercise(Exercise(name = "Assisted Dip", primaryMuscles = listOf("Chest")))
        val mediaFile = store.mediaStorage.save(byteArrayOf(1, 2, 3).inputStream(), "jpg")
        val variant =
            store.saveVariant(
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
        val plan =
            store.createPlan(
                "Upper",
                PlanVersion(createdAt = fixedNow, days = listOf(TrainingDay(name = "Push"))),
            )
        val session = WorkoutSession(startedAt = fixedNow, gymId = gym.id, durationSeconds = 1800)
        store.saveSession(session)

        val reloaded = makeStore(tempDir)
        assertFalse(reloaded.state.value.isEmptyFirstLaunch)
        assertEquals(WeightUnit.lb, reloaded.state.value.weightUnit)
        assertEquals(WorkoutColumn.TenRM, reloaded.state.value.workoutColumn)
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
    fun standardExercisesAreAddedOnceAndDeletedOnesStayDeleted(@TempDir tempDir: File) {
        val catalog = StandardExerciseCatalog.bundled
        val store = makeStore(tempDir)
        store.saveExercise(Exercise(name = "Bankdrücken"))
        assertEquals(catalog.exercises.size - 1, store.addStandardExercises(useGerman = true))
        val squat = store.state.value.snapshot.exercises.single { it.name == "Kniebeuge" }
        store.deleteExercise(squat.id)

        val restarted = makeStore(tempDir)
        assertEquals(0, restarted.addStandardExercises(useGerman = true))
        assertTrue(restarted.state.value.snapshot.exercises.none { it.id == squat.id })

        restarted.deleteAllData()
        assertEquals(catalog.exercises.size, restarted.addStandardExercises(useGerman = false))
    }

    @Test
    fun standardExercisesNeverOverwriteUnreadableData(@TempDir tempDir: File) {
        val dataFile = File(tempDir, "gym-data-v1.json")
        dataFile.writeText("not a backup")

        assertEquals(0, makeStore(tempDir).addStandardExercises(useGerman = true))
        assertEquals("not a backup", dataFile.readText())
    }

    @Test
    fun switchingUnitsKeepsTheStoredWeights(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val gym = store.addGym("Hotel Gym")!!
        val set = WorkoutSet(SetType.working, weight = 82.5, reps = 8)
        val session =
            WorkoutSession(
                startedAt = fixedNow,
                gymId = gym.id,
                exercises = listOf(SessionExercise(UUID.randomUUID(), sets = listOf(set))),
            )
        store.saveSession(session)

        store.setGymWeightUnit(gym.id, WeightUnit.lb)
        store.setWeightUnit(WeightUnit.lb)
        store.setWeightUnit(WeightUnit.kg)

        val reloaded = makeStore(tempDir).state.value.snapshot
        assertEquals(WeightUnit.lb, reloaded.weightUnitForGym(gym.id))
        assertEquals(WeightUnit.kg, reloaded.weightUnitForGym(null))
        assertEquals(listOf(session), reloaded.sessions)

        store.setGymWeightUnit(gym.id, null)
        assertEquals(WeightUnit.kg, store.state.value.snapshot.weightUnitForGym(gym.id))
    }

    @Test
    fun importedGymsKeepTheirUnitWithoutChangingTheDefaultOfAUsedApp(
        @TempDir oldDir: File,
        @TempDir newDir: File,
    ) {
        val old = makeStore(oldDir)
        old.setWeightUnit(WeightUnit.lb)
        val gym = old.addGym("Hotel Gym")!!
        val store = makeStore(newDir)
        store.saveSession(WorkoutSession(startedAt = fixedNow))

        store.mergeImportedSnapshot(store.previewBackup(old.exportBackupJson()).document.snapshot)

        val snapshot = store.state.value.snapshot
        assertEquals(WeightUnit.kg, snapshot.weightUnit)
        assertEquals(WeightUnit.lb, snapshot.weightUnitForGym(gym.id))
    }

    @Test
    fun restoringABackupKeepsItsChangesToStandardExercises(
        @TempDir oldDir: File,
        @TempDir newDir: File,
    ) {
        val old = makeStore(oldDir)
        old.addStandardExercises(useGerman = true)
        val changed = old.state.value.snapshot.variants.first().copy(settings = "Sitz 4")
        old.saveVariant(changed)
        val backup = old.exportBackupJson()

        val new = makeStore(newDir)
        new.addStandardExercises(useGerman = true)
        val preview = new.previewBackup(backup)
        assertEquals(listOf(changed), preview.addedVariants)
        new.mergeImportedSnapshot(preview.document.snapshot)

        val snapshot = new.state.value.snapshot
        assertEquals(old.state.value.snapshot.variants.size, snapshot.variants.size)
        assertEquals("Sitz 4", snapshot.variants.single { it.id == changed.id }.settings)
    }

    @Test
    fun instructionsAreFoundForOwnExercisesWithLocalizedEquipment(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val exercise = store.saveExercise(Exercise(name = "Bankdrücken (Langhantel)"))
        val variant = store.saveVariant(Variant(exerciseId = exercise.id, equipment = "Langhantel"))

        assertTrue(store.instructions(variant)!!.setup.de.isNotBlank())
    }

    @Test
    fun ownInstructionsAreKeptAfterARestartAndCanBeReset(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        store.addStandardExercises(useGerman = true)
        val standard = store.state.value.snapshot.variants.first()
        store.saveVariant(standard.copy(setup = "Sitz 4"))

        val reloaded = makeStore(tempDir)
        val edited = reloaded.state.value.snapshot.variants.single { it.id == standard.id }
        assertEquals("Sitz 4", reloaded.instructions(edited)?.setup?.de)
        assertEquals(
            store.instructions(standard)?.execution,
            reloaded.instructions(edited)?.execution,
        )

        reloaded.saveVariant(edited.copy(setup = null))
        assertEquals(
            reloaded.standardInstructions(standard),
            reloaded.instructions(
                reloaded.state.value.snapshot.variants.single { it.id == standard.id }
            ),
        )
    }

    @Test
    fun standardExercisesFollowTheAppLanguageUnlessTheyWereChanged(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        store.addStandardExercises(useGerman = true)
        val german = store.state.value.snapshot.exercises
        val renamed =
            store.saveExercise(
                german.first().copy(name = "Meine Übung", description = "Meine Notiz")
            )

        store.localizeStandardExercises(useGerman = false)
        val expected =
            StandardExerciseCatalog.bundled.exercises.drop(1).map { it.exercise(german = false) }
        assertEquals(
            (expected + renamed).toSet(),
            makeStore(tempDir).state.value.snapshot.exercises.toSet(),
        )

        store.localizeStandardExercises(useGerman = true)
        assertEquals(
            (german.drop(1) + renamed).toSet(),
            store.state.value.snapshot.exercises.toSet(),
        )
    }

    @Test
    fun activePlanFallsBackOnDelete(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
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
        val mediaFile = store.mediaStorage.save(byteArrayOf(4, 5, 6).inputStream(), "jpg")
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

    private class StoredMedia(val store: GymStore, val variant: Variant, val files: List<String>)

    private fun storeWithMedia(dir: File): StoredMedia {
        val store = makeStore(dir)
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val files = List(2) { store.mediaStorage.save(byteArrayOf(1).inputStream(), "jpg") }
        val variant =
            store.saveVariant(Variant(exerciseId = exercise.id, equipment = "Barbell"), files)
        return StoredMedia(store, variant, files)
    }

    /** Storing fails while a directory is in the way. */
    private fun blockStorage(dir: File) {
        File(dir, "gym-data-v1.json.tmp/blocker").mkdirs()
    }

    private val deletions =
        mapOf<String, (StoredMedia) -> Unit>(
            "variant" to { it.store.deleteVariant(it.variant.id) },
            "exercise" to { it.store.deleteExercise(it.variant.exerciseId) },
            "all data" to { it.store.deleteAllData() },
        )

    @ParameterizedTest
    @ValueSource(strings = ["variant", "exercise", "all data"])
    fun aDeletionThatCannotBeStoredKeepsTheMedia(deleted: String, @TempDir tempDir: File) {
        val media = storeWithMedia(tempDir)
        blockStorage(tempDir)

        deletions.getValue(deleted)(media)

        assertEquals(media.files, media.store.mediaFilesOf(media.variant.id))
    }

    @ParameterizedTest
    @ValueSource(strings = ["variant", "exercise", "all data"])
    fun aStoredDeletionRemovesTheMedia(deleted: String, @TempDir tempDir: File) {
        val media = storeWithMedia(tempDir)

        deletions.getValue(deleted)(media)

        assertTrue(media.files.all { media.store.mediaStorage.fileFor(it) == null })
    }

    @Test
    fun aFailedEditDeletesOnlyTheFileThatWasAddedInIt(@TempDir tempDir: File) {
        val media = storeWithMedia(tempDir)
        val added = media.store.mediaStorage.save(byteArrayOf(2).inputStream(), "jpg")
        val attachments = AttachmentDraft(media.files).remove(media.files[0]).add(added)
        blockStorage(tempDir)

        val saved = media.store.saveVariant(media.variant, attachments)

        assertNull(saved)
        assertEquals(media.files, media.store.mediaFilesOf(media.variant.id))
        assertNull(media.store.mediaStorage.fileFor(added))
    }

    @Test
    fun importWithoutActivePlanActivatesTheNewestPlanAndKeepsAnExistingChoice(
        @TempDir tempDir: File
    ) {
        val old =
            Plan(
                name = "Old",
                versions = listOf(PlanVersion(createdAt = fixedNow.minusSeconds(60))),
            )
        val new = Plan(name = "Upper", versions = listOf(PlanVersion(createdAt = fixedNow)))
        val store = makeStore(tempDir)

        store.mergeImportedSnapshot(GymDataSnapshot(plans = listOf(old, new)))
        assertEquals(new, store.state.value.activePlan)

        store.setActivePlan(old.id)
        store.mergeImportedSnapshot(
            GymDataSnapshot(
                plans =
                    listOf(
                        Plan(
                            name = "Newer",
                            versions = listOf(PlanVersion(createdAt = fixedNow.plusSeconds(60))),
                        )
                    )
            )
        )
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

    @Test
    fun planDurationIsStoredKeptByNewVersionsAndCanBeRemoved(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val version = PlanVersion(createdAt = fixedNow, days = listOf(TrainingDay(name = "Push")))
        val plan = store.createPlan("Split", version, durationCycles = 8)
        store.appendPlanVersion(
            PlanVersion(createdAt = fixedNow.plusSeconds(60), days = version.days),
            plan.id,
        )

        val reloaded = makeStore(tempDir)
        assertEquals(8, reloaded.state.value.snapshot.plans.single().durationCycles)

        reloaded.setPlanDuration(null, plan.id)
        assertNull(makeStore(tempDir).state.value.snapshot.plans.single().durationCycles)
    }

    @Test
    fun changingTheMachineSettingsKeepsTheRestOfTheVariant(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val exercise = store.saveExercise(Exercise(name = "Leg Extension"))
        val variant =
            store.saveVariant(
                Variant(exerciseId = exercise.id, equipment = "Machine", setup = "Sit upright"),
                listOf("seat.jpg"),
            )

        store.saveSettings(variant.id, " Seat 7 ")

        val state = store.state.value
        assertEquals(
            variant.copy(settings = "Seat 7"),
            state.snapshot.variants.first { it.id == variant.id },
        )
        assertEquals(listOf("seat.jpg"), state.localMediaByVariant[variant.id])
    }
}
