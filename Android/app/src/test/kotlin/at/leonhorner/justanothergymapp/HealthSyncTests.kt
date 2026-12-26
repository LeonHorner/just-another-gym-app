package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.health.HealthBodyWeight
import at.leonhorner.justanothergymapp.core.health.HealthRecordId
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightSource
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.health.HealthAvailability
import at.leonhorner.justanothergymapp.health.HealthClient
import at.leonhorner.justanothergymapp.health.HealthFeature
import at.leonhorner.justanothergymapp.health.HealthProblem
import at.leonhorner.justanothergymapp.health.HealthSync
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class HealthSyncTests {
    /** Keeps records like Health Connect: one per id. */
    private class FakeClient : HealthClient {
        var availability = HealthAvailability.AVAILABLE
        var allowed = HealthFeature.entries.toSet()
        var error: Exception? = null
        var onWrite: () -> Unit = {}
        val workouts = mutableMapOf<String, HealthWorkout>()
        val weights = mutableMapOf<UUID, BodyWeightEntry>()
        var records = emptyList<HealthBodyWeight>()

        override fun availability() = availability

        override suspend fun allowedFeatures() = allowed

        override suspend fun write(workout: HealthWorkout) {
            error?.let { throw it }
            workouts[workout.recordId] = workout
            onWrite()
        }

        override suspend fun deleteWorkout(sessionId: UUID) {
            error?.let { throw it }
            workouts.keys.removeAll { it.endsWith(sessionId.toString()) }
        }

        override suspend fun write(entry: BodyWeightEntry) {
            error?.let { throw it }
            weights[entry.id] = entry
        }

        override suspend fun deleteBodyWeight(entryId: UUID) {
            weights.remove(entryId)
        }

        override suspend fun bodyWeights(since: Instant) = records.filter { it.measuredAt > since }
    }

    @TempDir lateinit var folder: File

    private val now = Instant.parse("2026-12-24T08:00:00Z")
    private val client = FakeClient()
    private val backend = InMemoryPreferenceBackend()
    private lateinit var store: GymStore
    private lateinit var health: HealthSync

    @BeforeEach
    fun setUp() {
        store = GymStore(GymLocalStorage(folder), LocalMediaStorage(folder), { now })
        health = makeSync()
    }

    private fun makeSync() =
        HealthSync(store, client, backend, CoroutineScope(Dispatchers.Unconfined)) { "Push" }

    private fun session(duration: Int = 3600) =
        WorkoutSession(
            startedAt = now.minusSeconds(7200),
            durationSeconds = duration,
            exercises =
                listOf(
                    SessionExercise(
                        UUID.randomUUID(),
                        sets = List(15) { WorkoutSet(SetType.working) },
                    )
                ),
        )

    private fun bodyWeights() = store.state.value.snapshot.bodyWeights

    @Test
    fun nothingIsWrittenBeforeTheUserTurnsItOn() {
        store.saveSession(session())
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        health.sync()
        assertEquals(0, client.workouts.size + client.weights.size)
    }

    @Test
    fun onlyNewWorkoutsAreWrittenAndChangesReplaceThem() {
        val old = session()
        store.saveSession(old)
        health.turnOn(HealthFeature.WORKOUTS)
        val new = session()
        store.saveSession(new)
        store.saveSession(old.copy(durationSeconds = 60))
        store.saveSession(new.copy(durationSeconds = 1800))

        val written = client.workouts.values.single()
        assertEquals("Push", written.title)
        assertEquals(new.startedAt.plusSeconds(1800), written.end)
        assertNull(written.activeKilocalories)

        store.deleteSession(new.id)
        assertEquals(0, client.workouts.size)
    }

    @Test
    fun caloriesNeedTheirOwnSwitch() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        health.turnOn(HealthFeature.WORKOUTS)
        health.turnOn(HealthFeature.CALORIES)
        store.saveSession(session())
        assertEquals(200, client.workouts.values.single().activeKilocalories)

        health.turnOff(HealthFeature.WORKOUTS)
        assertEquals(emptySet<HealthFeature>(), health.state.value.enabled)
    }

    @Test
    fun aDeniedPermissionLeavesTheSwitchOff() {
        client.allowed = emptySet()
        health.turnOn(HealthFeature.WORKOUTS)
        assertEquals(emptySet<HealthFeature>(), health.state.value.enabled)
        assertEquals(HealthProblem.DENIED, health.state.value.problem)
    }

    @Test
    fun aFailedWriteKeepsTheWorkoutAndIsRepeatedAfterARestart() {
        health.turnOn(HealthFeature.WORKOUTS)
        client.error = SecurityException()
        store.saveSession(session())
        assertEquals(1, store.state.value.snapshot.sessions.size)
        assertNull(store.state.value.lastError)
        assertEquals(HealthProblem.DENIED, health.state.value.problem)

        client.error = null
        health = makeSync()
        health.sync()
        assertEquals(1, client.workouts.size)
        assertNull(health.state.value.problem)

        client.workouts.clear()
        health.sync()
        assertEquals(0, client.workouts.size)
    }

    @Test
    fun withoutHealthConnectWorkoutsAreStillSaved() {
        health.turnOn(HealthFeature.WORKOUTS)
        client.availability = HealthAvailability.NEEDS_INSTALL
        store.saveSession(session())
        assertEquals(1, store.state.value.snapshot.sessions.size)
        assertEquals(HealthProblem.NEEDS_INSTALL, health.state.value.problem)
    }

    @Test
    fun aWorkoutDeletedWhileItIsWrittenIsRemovedAgain() {
        health.turnOn(HealthFeature.WORKOUTS)
        val session = session()
        client.onWrite = {
            client.onWrite = {}
            store.deleteSession(session.id)
        }
        store.saveSession(session)
        health.sync()
        assertEquals(0, client.workouts.size)
    }

    @Test
    fun bodyWeightsAreReadOnceAndNotWrittenBack() {
        client.records =
            listOf(HealthBodyWeight(UUID.randomUUID(), "scale.1", now.minusSeconds(60), 78.2))
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        health.turnOn(HealthFeature.READ_BODY_WEIGHT)
        health.sync()

        assertEquals(BodyWeightSource.health, bodyWeights().single().source)
        assertEquals(0, client.weights.size)

        store.deleteBodyWeight(bodyWeights().single().id)
        health.sync()
        assertEquals(0, bodyWeights().size)
    }

    @Test
    fun ownBodyWeightsAreWrittenChangedAndDeleted() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        val entry = BodyWeightEntry(measuredAt = now, weight = 80.0)
        store.saveBodyWeight(entry)
        store.saveBodyWeight(entry.copy(weight = 79.5))
        assertEquals(79.5, client.weights.values.single().weight)

        store.deleteBodyWeight(entry.id)
        assertEquals(0, client.weights.size)
    }

    @Test
    fun deletingAllDataKeepsTheHealthDataAndTurnsEverythingOff() {
        health.turnOn(HealthFeature.WORKOUTS)
        store.saveSession(session())
        store.deleteAllData()
        health.sync()
        assertEquals(1, client.workouts.size)
        assertEquals(emptySet<HealthFeature>(), health.state.value.enabled)
        assertEquals(true, health.hasRecords(HealthFeature.WORKOUTS))
    }

    @Test
    fun turningOffTheBodyWeightCanAlsoRemoveItFromHealthConnect() {
        listOf(HealthFeature.WORKOUTS, HealthFeature.CALORIES, HealthFeature.WRITE_BODY_WEIGHT)
            .forEach(health::turnOn)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        assertEquals(true, health.hasRecords(HealthFeature.WRITE_BODY_WEIGHT))

        health.turnOffBodyWeight(deletesRecords = false)
        assertEquals(setOf(HealthFeature.WORKOUTS), health.state.value.enabled)
        assertEquals(1, client.weights.size)
        assertEquals(true, health.hasRecords(HealthFeature.WRITE_BODY_WEIGHT))

        // Also works when writing is already turned off.
        health.turnOffBodyWeight(deletesRecords = true)
        store.deleteAllBodyWeights()
        assertEquals(0, client.weights.size)
        assertEquals(0, bodyWeights().size)
        assertEquals(false, health.hasRecords(HealthFeature.WRITE_BODY_WEIGHT))
    }

    @Test
    fun turningOffTheWorkoutsKeepsOrDeletesTheWrittenOnes() {
        health.turnOn(HealthFeature.WORKOUTS)
        assertEquals(false, health.hasRecords(HealthFeature.WORKOUTS))
        store.saveSession(session())
        health.turnOff(HealthFeature.WORKOUTS)
        assertEquals(1, client.workouts.size)
        assertEquals(true, health.hasRecords(HealthFeature.WORKOUTS))

        health.turnOn(HealthFeature.WORKOUTS)
        health.turnOff(HealthFeature.WORKOUTS, deletesRecords = true)
        assertEquals(0, client.workouts.size)
        assertEquals(false, health.hasRecords(HealthFeature.WORKOUTS))
        assertEquals(1, store.state.value.snapshot.sessions.size)
    }

    @Test
    fun turningOffTheCaloriesCanRemoveThemFromTheWrittenWorkouts() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        health.turnOn(HealthFeature.WORKOUTS)
        health.turnOn(HealthFeature.CALORIES)
        assertEquals(false, health.hasRecords(HealthFeature.CALORIES))
        store.saveSession(session())
        assertEquals(true, health.hasRecords(HealthFeature.CALORIES))

        health.turnOff(HealthFeature.CALORIES, deletesRecords = true)
        assertNull(client.workouts.values.single().activeKilocalories)
        assertEquals(false, health.hasRecords(HealthFeature.CALORIES))
        assertEquals(setOf(HealthFeature.WORKOUTS), health.state.value.enabled)
    }

    @Test
    fun aWorkoutThatIsBeingWrittenIsDeletedToo() {
        health.turnOn(HealthFeature.WORKOUTS)
        health.turnOn(HealthFeature.CALORIES)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        client.onWrite = {
            client.onWrite = {}
            health.turnOff(HealthFeature.WORKOUTS, deletesRecords = true)
        }
        store.saveSession(session())
        assertEquals(0, client.workouts.size)
    }

    @Test
    fun anEarlierAnswerToDeleteIsNotForgotten() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        client.availability = HealthAvailability.NEEDS_INSTALL
        health.turnOff(HealthFeature.WRITE_BODY_WEIGHT, deletesRecords = true)
        assertEquals(false, health.hasRecords(HealthFeature.WRITE_BODY_WEIGHT))
        health.turnOffBodyWeight(deletesRecords = false)

        client.availability = HealthAvailability.AVAILABLE
        health.sync()
        assertEquals(0, client.weights.size)
    }

    @Test
    fun aFailedDeletionIsRepeatedEvenWhenEverythingIsTurnedOff() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 80.0))
        client.availability =
            HealthAvailability.entries.first { it != HealthAvailability.AVAILABLE }
        health.turnOffBodyWeight(deletesRecords = true)
        assertEquals(1, client.weights.size)

        client.availability = HealthAvailability.AVAILABLE
        makeSync().sync()
        assertEquals(0, client.weights.size)
    }

    @Test
    fun ownRecordsFoundInHealthConnectCanBeDeletedAgain() {
        val entry = BodyWeightEntry(measuredAt = now, weight = 80.0)
        client.weights[entry.id] = entry
        client.records =
            listOf(
                HealthBodyWeight(UUID.randomUUID(), HealthRecordId.bodyWeight(entry.id), now, 80.0)
            )
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        health.turnOn(HealthFeature.READ_BODY_WEIGHT)
        assertEquals(listOf(entry), bodyWeights())

        store.deleteBodyWeight(entry.id)
        assertEquals(0, client.weights.size)
    }
}
