package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.PlanChange
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutLayoutEntry
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.WorkoutImprovement
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.RecentWorkoutLayout
import at.leonhorner.justanothergymapp.data.search
import at.leonhorner.justanothergymapp.data.variantOptions
import at.leonhorner.justanothergymapp.training.CompletedWorkout
import at.leonhorner.justanothergymapp.training.SessionEditing
import at.leonhorner.justanothergymapp.training.trainingDayName
import java.io.File
import java.time.Instant
import java.util.Locale
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

/** Finished and past workouts. */
class WorkoutReviewTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File) =
        GymStore(GymLocalStorage(dir), LocalMediaStorage(dir), now = { fixedNow })

    private fun makeSession(
        weight: Double = 60.0,
        startedAt: Instant = fixedNow,
        variantId: UUID = UUID.randomUUID(),
    ) =
        WorkoutSession(
            startedAt = startedAt,
            durationSeconds = 3600,
            exercises =
                listOf(
                    SessionExercise(
                        variantId,
                        note = "Seat 4",
                        sets = listOf(WorkoutSet(SetType.working, weight, 8)),
                    )
                ),
        )

    private fun SessionEditing.withWeight(weight: Double) = update { session ->
        session.copy(
            exercises =
                session.exercises.map {
                    it.copy(sets = listOf(WorkoutSet(SetType.working, weight, 8)))
                }
        )
    }

    @Test
    fun pastWorkoutCannotBeChangedUntilEditingStarts() {
        val session = makeSession()

        val editing = SessionEditing(session).withWeight(100.0)

        assertFalse(editing.isEditing)
        assertFalse(editing.hasChanges)
        assertEquals(session, editing.session)
    }

    @Test
    fun savingKeepsTheChangesAndReturnsToViewMode() {
        val changed = SessionEditing(makeSession()).begin().withWeight(62.5)
        assertTrue(changed.hasChanges)

        val saved = changed.commit()

        assertFalse(saved.isEditing)
        assertFalse(saved.hasChanges)
        assertEquals(62.5, saved.session.exercises[0].sets[0].weight)
    }

    @Test
    fun cancellingRestoresTheLastSavedState() {
        val saved = SessionEditing(makeSession()).begin().withWeight(62.5).commit()

        val cancelled = saved.begin().withWeight(1.0).cancel()

        assertFalse(cancelled.isEditing)
        assertEquals(saved.session, cancelled.session)
    }

    @Test
    fun editingWithoutChangesHasNothingToSave() {
        assertFalse(SessionEditing(makeSession()).begin().hasChanges)
    }

    @Test
    fun anExerciseIsAddedWithTheValuesOfTheLastTime() {
        val added = UUID.randomUUID()
        fun past(days: Long, weight: Double) =
            WorkoutSession(
                startedAt = Instant.ofEpochSecond(1_800_000_000).minusSeconds(days * 86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            added,
                            sets =
                                listOf(
                                    WorkoutSet(SetType.warmUp, 20.0, 8),
                                    WorkoutSet(SetType.working, weight, 10),
                                ),
                        )
                    ),
            )
        val session = makeSession()

        val changed =
            SessionEditing(session)
                .begin()
                .addExercise(added, listOf(past(9, 40.0), past(2, 45.0)))
                .commit()
                .session

        assertEquals(session.exercises, changed.exercises.dropLast(1))
        assertEquals(
            SessionExercise(added, sets = listOf(WorkoutSet(SetType.working, 45.0, 10))),
            changed.exercises.last(),
        )
    }

    @Test
    fun setsAndExercisesWithoutValuesAreNotSaved() {
        val session = makeSession()

        val changed =
            SessionEditing(session).begin().addExercise(UUID.randomUUID(), emptyList()).update {
                current ->
                val first = current.exercises[0]
                current.copy(
                    exercises =
                        listOf(first.copy(sets = first.sets + WorkoutSet(SetType.working))) +
                            current.exercises.drop(1)
                )
            }

        assertEquals(session.exercises, changed.commit().session.exercises)
    }

    @Test
    fun variantsAreSortedAndFoundByExerciseAndEquipment() {
        val bench = Exercise(name = "Bankdrücken")
        val row = Exercise(name = "Rudern")
        fun variant(exercise: Exercise, equipment: String) =
            Variant(exerciseId = exercise.id, equipment = equipment)
        val variants =
            listOf(variant(row, "Cable"), variant(bench, "Dumbbell"), variant(bench, "Barbell"))

        val options =
            GymDataSnapshot(exercises = listOf(row, bench), variants = variants)
                .variantOptions(variants, isGerman = true)

        assertEquals(
            listOf("Bankdrücken · Kurzhantel", "Bankdrücken · Langhantel", "Rudern · Kabelzug"),
            options.map { it.displayName },
        )
        assertEquals(listOf(variants[1].id), options.search("bankdruck kurz").map { it.id })
        assertEquals(options, options.search(" "))
    }

    @Test
    fun completedWorkoutIsComparedWithTheStoredHistory(@TempDir dir: File) {
        val store = makeStore(dir)
        val exercise = store.saveExercise(Exercise(name = "Squat"))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                )
            )
        store.saveSession(
            makeSession(startedAt = fixedNow.minusSeconds(86_400), variantId = variant.id)
        )
        val session = makeSession(weight = 62.5, variantId = variant.id)
        store.saveSession(session)

        val summary = CompletedWorkout.from(session, "Legs", store.state.value.snapshot).summary

        assertEquals(500.0, summary.tonnage)
        assertEquals(1, summary.improvedExerciseCount)
        assertEquals(
            WorkoutImprovement.MoreWeight(from = 60.0, to = 62.5),
            summary.exercises.first().improvements.first(),
        )
    }

    /** A store with a plan day of two exercises, and a workout that trained only the first one. */
    private fun storeWithShortenedWorkout(dir: File): Pair<GymStore, WorkoutSession> {
        val store = makeStore(dir)
        val exercises = listOf("Squat", "Row").map { store.saveExercise(Exercise(name = it)) }
        val day =
            TrainingDay(
                name = "Legs",
                exercises =
                    exercises.map {
                        PlanExercise(exerciseId = it.id, sets = 3, repRange = RepRange(8, 12))
                    },
            )
        val version = PlanVersion(createdAt = fixedNow, days = listOf(day))
        store.createPlan("Plan", version)
        val session = makeSession().copy(planVersionId = version.id, trainingDayId = day.id)
        store.saveSession(session, layout(exercises.first().id))
        return store to session
    }

    private fun layout(exerciseId: UUID) =
        listOf(
            WorkoutLayoutEntry(
                planIndex = 0,
                exerciseId = exerciseId,
                workingSets = 3,
                hasLoggedWorkingSet = true,
                repRange = RepRange(8, 12),
                restSeconds = 90,
            )
        )

    @Test
    fun aSavedWorkoutOffersThePlanUpdateAlsoAfterARestart(@TempDir dir: File) {
        val (_, session) = storeWithShortenedWorkout(dir)

        val update = makeStore(dir).planUpdate(session)

        val removed = update?.changes?.single() as PlanChange.Removed
        assertEquals("Row", makeStore(dir).exerciseName(removed.exerciseId))
    }

    private fun GymStore.exerciseName(id: UUID) =
        state.value.snapshot.exercises.single { it.id == id }.name

    @Test
    fun anEditedOrDeletedWorkoutNoLongerOffersThePlanUpdate(@TempDir dir: File) {
        val (store, session) = storeWithShortenedWorkout(dir)

        store.saveSession(session.copy(durationSeconds = 60))
        assertNull(store.planUpdate(session))

        store.saveSession(session, layout(UUID.randomUUID()))
        store.deleteSession(session.id)
        assertTrue(store.state.value.recentWorkoutLayouts.isEmpty())
    }

    @Test
    fun onlyTheLastWorkoutsKeepTheirArrangement(@TempDir dir: File) {
        val (store, first) = storeWithShortenedWorkout(dir)

        repeat(RecentWorkoutLayout.LIMIT) {
            store.saveSession(first.copy(id = UUID.randomUUID()), layout(UUID.randomUUID()))
        }

        assertEquals(RecentWorkoutLayout.LIMIT, store.state.value.recentWorkoutLayouts.size)
        assertNull(store.planUpdate(first))
    }

    @Test
    fun workoutIsNamedAfterItsPlanDayAlsoWhenANewerPlanVersionExists(@TempDir dir: File) {
        val store = makeStore(dir)
        val day = TrainingDay(name = "Upper A")
        val version = PlanVersion(createdAt = fixedNow, days = listOf(day))
        val plan = store.createPlan("Plan", version)
        store.appendPlanVersion(
            PlanVersion(
                createdAt = fixedNow.plusSeconds(60),
                days = listOf(TrainingDay(name = "New")),
            ),
            plan.id,
        )
        val snapshot = store.state.value.snapshot
        val session = makeSession().copy(planVersionId = version.id, trainingDayId = day.id)

        assertEquals("Upper A", snapshot.trainingDayName(session))
        assertNull(snapshot.trainingDayName(session.copy(trainingDayId = UUID.randomUUID())))
        assertNull(snapshot.trainingDayName(makeSession()))
    }

    @Test
    fun loggedSetsAreDescribedWithLoadRepetitionsDistanceAndTime() {
        fun text(set: WorkoutSet, kind: WeightKind = WeightKind.absolute) =
            AppFormatting.formatLoggedSet(set, kind, WeightUnit.kg, Locale.US)

        assertEquals("60 kg × 8", text(WorkoutSet(SetType.working, 60.0, 8)))
        assertEquals("−20 kg × 8", text(WorkoutSet(SetType.working, 20.0, 8), WeightKind.assisted))
        assertEquals(
            "400 m · 2:05",
            text(WorkoutSet(SetType.working, distanceMeters = 400.0, durationSeconds = 125)),
        )
    }

    @Test
    fun setsInShortFormRepeatTheWeightOnlyWhenItChanges() {
        fun text(vararg sets: WorkoutSet, kind: WeightKind = WeightKind.absolute) =
            AppFormatting.formatSets(sets.toList(), kind, WeightUnit.kg, Locale.US)
        fun set(weight: Double?, reps: Int?) = WorkoutSet(SetType.working, weight, reps)

        assertEquals("", text())
        assertEquals(
            "60 kg × 10 · 9, 55 kg × 12, 60 kg × 8",
            text(set(60.0, 10), set(60.0, 9), set(55.0, 12), set(60.0, 8)),
        )
        assertEquals(
            "BW × 12 · 10",
            text(set(null, 12), set(5.0, 10), kind = WeightKind.bodyweight),
        )
        // Nothing can be added to a set without repetitions or with a distance or time.
        assertEquals("60 kg × —, 60 kg × 8", text(set(60.0, null), set(60.0, 8)))
        assertEquals(
            "60 kg × 8, 60 kg × 8 · 0:30, 60 kg × 8",
            text(set(60.0, 8), set(60.0, 8).copy(durationSeconds = 30), set(60.0, 8)),
        )
    }

    @Test
    fun improvementsAreDescribedInBothLanguages() {
        fun text(
            improvement: WorkoutImprovement,
            isGerman: Boolean,
            kind: WeightKind = WeightKind.absolute,
        ) = AppFormatting.improvementText(improvement, kind, WeightUnit.kg, isGerman, Locale.US)

        assertEquals(
            "2.5 kg more than last time",
            text(WorkoutImprovement.MoreWeight(60.0, 62.5), false),
        )
        assertEquals(
            "5 kg weniger Unterstützung als beim letzten Mal",
            text(WorkoutImprovement.MoreWeight(25.0, 20.0), true, WeightKind.assisted),
        )
        assertEquals("1 more rep than last time", text(WorkoutImprovement.MoreReps(1), false))
        assertEquals(
            "3 Wiederholungen mehr als beim letzten Mal",
            text(WorkoutImprovement.MoreReps(3), true),
        )
        assertEquals(
            "Neues Bestgewicht: 62.5 kg",
            text(WorkoutImprovement.RecordWeight(62.5), true),
        )
    }
}
