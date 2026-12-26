package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.health.HealthBodyWeight
import at.leonhorner.justanothergymapp.core.health.HealthBodyWeightImport
import at.leonhorner.justanothergymapp.core.health.HealthOutbox
import at.leonhorner.justanothergymapp.core.health.HealthRecordId
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightSource
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class HealthTests {
    private val start = Instant.ofEpochSecond(1_800_000_000)

    private fun session(duration: Int?) =
        WorkoutSession(
            startedAt = start,
            durationSeconds = duration,
            exercises =
                listOf(
                    SessionExercise(
                        UUID.randomUUID(),
                        sets = List(15) { WorkoutSet(SetType.working) },
                    )
                ),
        )

    @Test
    fun aWorkoutKeepsItsRecordIdStartEndAndTitle() {
        val session = session(3600)
        val first = HealthWorkout.from(session, "Push", false, emptyList())!!
        val second = HealthWorkout.from(session, "Pull", false, emptyList())!!

        assertEquals("justanothergymapp.workout.${session.id}", first.recordId)
        assertEquals(first.recordId, second.recordId)
        assertEquals("Push", first.title)
        assertEquals(start, first.start)
        assertEquals(start.plusSeconds(3600), first.end)
        assertNull(first.activeKilocalories)
    }

    @Test
    fun aWorkoutWithoutADurationIsNotWritten() {
        for (duration in listOf(null, 0, -5)) {
            assertNull(HealthWorkout.from(session(duration), "Push", true, emptyList()))
        }
    }

    @Test
    fun caloriesAreOnlyEstimatedWhenTurnedOnAndABodyWeightExists() {
        val weights = listOf(BodyWeightEntry(measuredAt = start, weight = 80.0))
        assertEquals(200, HealthWorkout.from(session(3600), "", true, weights)?.activeKilocalories)
        assertEquals(200, HealthWorkout.from(session(7200), "", true, weights)?.activeKilocalories)
        assertNull(HealthWorkout.from(session(3600), "", true, emptyList())?.activeKilocalories)
        assertNull(HealthWorkout.from(session(3600), "", false, weights)?.activeKilocalories)
    }

    @Test
    fun recordIdsOfBodyWeightsLeadBackToTheEntry() {
        val id = UUID.randomUUID()
        assertEquals(id, HealthRecordId.bodyWeightEntryId(HealthRecordId.bodyWeight(id)))
        assertNull(HealthRecordId.bodyWeightEntryId(HealthRecordId.workout(id)))
        assertNull(HealthRecordId.bodyWeightEntryId("justanothergymapp.weight.unknown"))
        assertNull(HealthRecordId.bodyWeightEntryId(null))
    }

    private fun changes(
        records: List<HealthBodyWeight>,
        existing: List<BodyWeightEntry> = emptyList(),
        ignored: Set<UUID> = emptySet(),
    ) = HealthBodyWeightImport.changes(records, existing, ignored)

    private fun record(
        seconds: Long,
        weight: Double,
        id: UUID = UUID.randomUUID(),
        recordId: String? = null,
    ) = HealthBodyWeight(id, recordId, start.plusSeconds(seconds), weight)

    @Test
    fun recordsOfOtherAppsAreAddedOnceAndUpdatedByTheirId() {
        val record = record(0, 78.2, recordId = "scale.1")
        val entry = BodyWeightEntry(record.id, start, 78.2, BodyWeightSource.health)
        assertEquals(listOf(entry), changes(listOf(record)))
        assertEquals(emptyList<BodyWeightEntry>(), changes(listOf(record), listOf(entry)))
        assertEquals(
            listOf(77.9),
            changes(listOf(record.copy(weight = 77.9)), listOf(entry)).map { it.weight },
        )
    }

    @Test
    fun ownRecordsAreRestoredWhenTheEntryIsMissingButNeverOverwriteIt() {
        val entry = BodyWeightEntry(measuredAt = start, weight = 78.2)
        val records = listOf(record(0, 70.0, recordId = HealthRecordId.bodyWeight(entry.id)))
        assertEquals(emptyList<BodyWeightEntry>(), changes(records, listOf(entry)))
        assertEquals(listOf(BodyWeightEntry(entry.id, start, 70.0)), changes(records))
        assertEquals(emptyList<BodyWeightEntry>(), changes(records, ignored = setOf(entry.id)))
    }

    @Test
    fun theSameMeasurementFromAnotherAppIsNotAddedTwice() {
        val existing = listOf(BodyWeightEntry(measuredAt = start, weight = 78.2))
        assertEquals(0, changes(listOf(record(60, 78.21)), existing).size)
        assertEquals(1, changes(listOf(record(61, 78.2)), existing).size)
        assertEquals(1, changes(listOf(record(0, 78.4)), existing).size)
        assertEquals(1, changes(listOf(record(0, 90.0), record(5, 90.0))).size)
    }

    @Test
    fun deletedImplausibleAndMissingRecordsChangeNothing() {
        val entry =
            BodyWeightEntry(measuredAt = start, weight = 78.2, source = BodyWeightSource.health)
        assertEquals(
            0,
            changes(listOf(record(0, 78.2, id = entry.id)), ignored = setOf(entry.id)).size,
        )
        assertEquals(0, changes(listOf(record(0, 5.0))).size)
        assertEquals(0, changes(emptyList(), listOf(entry)).size)
    }

    @Test
    fun theOutboxWritesNewItemsAndChangesOnlyWhatWasWrittenBefore() {
        val new = UUID.randomUUID()
        val queue =
            HealthOutbox.Queue().saved(new, isNew = true).saved(UUID.randomUUID(), isNew = false)
        assertEquals(setOf(new), queue.toWrite)

        val written = queue.finishedWriting(new)
        assertEquals(emptySet<UUID>(), written.toWrite)
        assertEquals(setOf(new), written.saved(new, isNew = false).toWrite)
    }

    @Test
    fun theOutboxDeletesOnlyWhatWasWrittenBefore() {
        val written = UUID.randomUUID()
        val unwritten = UUID.randomUUID()
        val queue =
            HealthOutbox.Queue()
                .saved(written, isNew = true)
                .finishedWriting(written)
                .saved(unwritten, isNew = true)
                .deleted(written)
                .deleted(unwritten)
        assertEquals(setOf(written), queue.toDelete)
        assertEquals(emptySet<UUID>(), queue.toWrite)
        assertEquals(HealthOutbox.Queue(), queue.finishedDeleting(written))
    }

    @Test
    fun turningWritingOffForgetsOpenWorkButNotWhatWasWritten() {
        val id = UUID.randomUUID()
        val queue =
            HealthOutbox.Queue()
                .saved(id, isNew = true)
                .finishedWriting(id)
                .saved(id, isNew = false)
        assertEquals(HealthOutbox.Queue(written = setOf(id)), queue.withoutOpenWork())
    }

    @Test
    fun theOutboxCanBeStored() {
        val outbox =
            HealthOutbox(
                HealthOutbox.Queue().saved(UUID.randomUUID(), isNew = true),
                ignoredBodyWeightIds = setOf(UUID.randomUUID()),
            )
        assertEquals(
            outbox,
            Json.decodeFromString<HealthOutbox>(
                Json.encodeToString(HealthOutbox.serializer(), outbox)
            ),
        )
    }

    @Test
    fun everythingWrittenOrFoundBeforeCanBeDeletedAtOnce() {
        val written = UUID.randomUUID()
        val found = UUID.randomUUID()
        val running = UUID.randomUUID()
        val queue =
            HealthOutbox.Queue()
                .saved(written, isNew = true)
                .finishedWriting(written)
                .found(found)
                .saved(running, isNew = true)
        assertEquals(true, queue.hasRecords)
        val deleting = queue.deletingAll()
        assertEquals(emptySet<UUID>(), deleting.toWrite)
        assertEquals(setOf(written, found, running), deleting.toDelete)
        assertEquals(false, deleting.hasRecords)
    }

    @Test
    fun onlyWorkoutsWithCaloriesAreWrittenAgain() {
        val with = UUID.randomUUID()
        val without = UUID.randomUUID()
        val outbox =
            HealthOutbox()
                .finishedWritingWorkout(with, withCalories = true)
                .finishedWritingWorkout(without, withCalories = false)
                .rewritingWorkoutsWithCalories()
        assertEquals(setOf(with), outbox.workouts.toWrite)
        assertEquals(
            emptySet<UUID>(),
            outbox.finishedWritingWorkout(with, withCalories = false).workoutsWithCalories,
        )
    }

    @Test
    fun workoutsStoredByTheBetaMayAllHaveCalories() {
        val id = UUID.randomUUID()
        val stored = """{"workouts":{"written":["$id"]}}"""
        assertEquals(setOf(id), Json.decodeFromString<HealthOutbox>(stored).workoutsWithCalories)
        val outbox = HealthOutbox().finishedWritingWorkout(id, withCalories = false)
        assertEquals(
            outbox,
            Json.decodeFromString<HealthOutbox>(
                Json.encodeToString(HealthOutbox.serializer(), outbox)
            ),
        )
    }
}
