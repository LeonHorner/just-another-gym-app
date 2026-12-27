package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class InactiveGymTests {
    private val active = Gym(name = "North")
    private val inactive = Gym(name = "South", isInactive = true)
    private val snapshot = GymDataSnapshot(gyms = listOf(inactive, active))

    @Test
    fun onlyActiveGymsAreOfferedForANewWorkout() {
        assertEquals(listOf(active), snapshot.activeGyms)
    }

    @Test
    fun aBackupKeepsWhichGymsAreInactive() {
        val json = BackupCodec.export(snapshot, Instant.EPOCH)

        assertEquals(snapshot.gyms, BackupCodec.decode(json).snapshot.gyms)
    }

    @Test
    fun aGymInAnOlderFileIsActive() {
        val id = UUID.randomUUID()
        val json =
            """{"formatVersion": 1, "exportedAt": "2026-01-01T00:00:00Z", "weightUnit": "kg",
               "gyms": [{"id": "$id", "name": "North"}]}"""

        assertEquals(listOf(Gym(id, "North")), BackupCodec.decode(json).snapshot.gyms)
    }

    @Test
    fun theExportForAiAssistantsSaysWhichGymIsNoLongerUsed() {
        val text = AIExporter.buildExportText(snapshot, now = Instant.EPOCH)

        assertTrue(text.contains("- Gym: South (no longer used)\n- Gym: North\n"))
    }
}
