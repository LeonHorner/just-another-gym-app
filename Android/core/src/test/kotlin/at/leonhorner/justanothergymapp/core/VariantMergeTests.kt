package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.PlateSetAssignment
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.lastTrained
import at.leonhorner.justanothergymapp.core.model.mergeCandidates
import at.leonhorner.justanothergymapp.core.model.mergingVariants
import at.leonhorner.justanothergymapp.core.model.workoutCount
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class VariantMergeTests {
    private val press = Exercise(name = "Leg Press")
    private val north = Gym(name = "North")
    private val south = Gym(name = "South")

    private fun variant(
        vararg gyms: Gym,
        kind: WeightKind = WeightKind.absolute,
        settings: String = "",
        name: String? = null,
    ) =
        Variant(
            exerciseId = press.id,
            gymIds = gyms.map { it.id },
            equipment = "Machine",
            weightKind = kind,
            settings = settings,
            name = name,
        )

    private fun session(day: Long, vararg uses: Pair<Variant, Double>) =
        WorkoutSession(
            startedAt = Instant.ofEpochSecond(day * 86_400),
            exercises =
                uses.map { (variant, weight) ->
                    SessionExercise(
                        variantId = variant.id,
                        sets = listOf(WorkoutSet(SetType.working, weight, 10)),
                    )
                },
        )

    private fun snapshot(
        variants: List<Variant>,
        sessions: List<WorkoutSession> = emptyList(),
        gyms: List<Gym> = listOf(north, south),
    ) =
        GymDataSnapshot(
            gyms = gyms,
            exercises = listOf(press),
            variants = variants,
            sessions = sessions,
        )

    @Test
    fun allSetsAndGymsBelongToTheKeptVariantAndNothingElseChanges() {
        val first = variant(north)
        val second = variant(south)
        val unrelated = variant(south)
        val sessions =
            listOf(
                session(1, first to 80.0),
                session(2, second to 90.0),
                session(3, unrelated to 50.0),
                session(4, first to 85.0, second to 95.0),
            )
        val before = snapshot(listOf(first, second, unrelated), sessions)

        val after = before.mergingVariants(setOf(first.id, second.id), second.id)!!

        assertEquals(
            listOf(second.copy(gymIds = listOf(south.id, north.id)), unrelated),
            after.variants,
        )
        assertEquals(sessions.map { it.id }, after.sessions.map { it.id })
        assertEquals(
            sessions.map { session -> session.exercises.map { it.sets } },
            after.sessions.map { session -> session.exercises.map { it.sets } },
        )
        assertEquals(
            listOf(
                listOf(second.id),
                listOf(second.id),
                listOf(unrelated.id),
                listOf(second.id, second.id),
            ),
            after.sessions.map { session -> session.exercises.map { it.variantId } },
        )
        assertEquals(3, after.workoutCount(setOf(second.id)))
        assertEquals(before.exercises, after.exercises)
    }

    @Test
    fun theKeptVariantTakesOverOnlyWhatItHasNotSetAndNoMachineSettingIsLost() {
        val kept = variant(north, settings = "Seat 4").copy(weightStep = 5.0, setup = "Own setup")
        val other =
            variant(south, settings = "Pad 2", name = "Technogym")
                .copy(weightStep = 2.5, setup = "Other setup", execution = "Other execution")
        val same = variant(north, settings = "Seat 4\nPad 2", name = "Matrix")

        val after =
            snapshot(listOf(kept, other, same))
                .mergingVariants(setOf(kept.id, other.id, same.id), kept.id)!!

        assertEquals(
            listOf(
                kept.copy(
                    gymIds = listOf(north.id, south.id),
                    name = "Technogym",
                    settings = "Seat 4\nPad 2",
                    execution = "Other execution",
                )
            ),
            after.variants,
        )
    }

    @Test
    fun thePlateSetOfEachGymFollowsAndTheOneOfTheKeptVariantWins() {
        val first = variant(north)
        val second = variant(south)
        val own = PlateSet(name = "Own", plates = emptyList())
        val other = PlateSet(name = "Other", plates = emptyList())
        val gyms =
            listOf(
                north.copy(
                    plateSets = listOf(own, other),
                    plateSetAssignments =
                        listOf(
                            PlateSetAssignment(second.id, other.id),
                            PlateSetAssignment(first.id, own.id),
                        ),
                ),
                south.copy(
                    plateSets = listOf(own, other),
                    plateSetAssignments = listOf(PlateSetAssignment(second.id, other.id)),
                ),
            )

        val after =
            snapshot(listOf(first, second), gyms = gyms)
                .mergingVariants(setOf(first.id, second.id), first.id)!!

        assertEquals(
            listOf(
                listOf(PlateSetAssignment(first.id, own.id)),
                listOf(PlateSetAssignment(first.id, other.id)),
            ),
            after.gyms.map { it.plateSetAssignments },
        )
    }

    @Test
    fun aSingleVariantAnUnknownOneAndDifferentKindsOrExercisesAreRejected() {
        val first = variant(north)
        val assisted = variant(south, kind = WeightKind.assisted)
        val foreign = Variant(exerciseId = UUID.randomUUID(), equipment = "Machine")
        val data = snapshot(listOf(first, assisted, foreign))

        assertNull(data.mergingVariants(setOf(first.id), first.id))
        assertNull(data.mergingVariants(setOf(first.id, UUID.randomUUID()), first.id))
        assertNull(data.mergingVariants(setOf(first.id, assisted.id), first.id))
        assertNull(data.mergingVariants(setOf(first.id, foreign.id), first.id))
        assertNull(data.mergingVariants(setOf(first.id, assisted.id), foreign.id))
    }

    @Test
    fun onlyVariantsOfSingleGymsWithAGymOrAWorkoutAreOffered() {
        val assigned = variant(north)
        val trained = variant()
        val unused = variant()
        val everywhere = variant().copy(gymAvailability = GymAvailability.allGyms)
        val data =
            snapshot(
                listOf(assigned, trained, unused, everywhere),
                listOf(session(1, trained to 80.0, everywhere to 20.0)),
            )

        assertEquals(listOf(assigned, trained), data.mergeCandidates(press.id))
        assertEquals(emptyList<Variant>(), data.mergeCandidates(UUID.randomUUID()))
    }

    @Test
    fun theVariantTrainedLastIsFoundAndTheFirstOneWithoutAWorkout() {
        val first = variant(north)
        val second = variant(south)
        val trained =
            snapshot(
                listOf(first, second),
                listOf(session(2, second to 90.0), session(1, first to 80.0)),
            )

        assertEquals(second, trained.lastTrained(listOf(first, second)))
        assertEquals(first, trained.lastTrained(listOf(first)))
        assertEquals(first, snapshot(listOf(first, second)).lastTrained(listOf(first, second)))
        assertNull(trained.lastTrained(emptyList()))
    }
}
