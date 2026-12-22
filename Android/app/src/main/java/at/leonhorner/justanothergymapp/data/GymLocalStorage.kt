package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant

@Serializable
data class GymLocalMeta(
    val version: Int = CURRENT_VERSION,
    val showRIRColumn: Boolean = false,
    val lastSelectedGymId: String? = null,
    val activePlanId: String? = null,
    val hasRequestedNotificationPermission: Boolean = false,
    val localMediaByVariant: Map<String, List<String>> = emptyMap(),
    val offeredStandardExerciseIds: List<String> = emptyList(),
) {
    companion object {
        const val CURRENT_VERSION = 1
    }
}

/**
 * Atomic local JSON storage using `BackupCodec` for domain data (guaranteeing
 * iOS ↔ Android compatibility) and a versioned metadata file for app-only settings.
 */
class GymLocalStorage(private val baseDir: File) {
    private val snapshotFile: File
        get() = File(baseDir, "gym-data-v1.json")

    private val metaFile: File
        get() = File(baseDir, "gym-meta-v1.json")

    private val json = Json {
        prettyPrint = true
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun loadSnapshot(): GymDataSnapshot {
        val file = snapshotFile
        if (!file.exists()) return GymDataSnapshot()
        return BackupCodec.decode(file.readText(Charsets.UTF_8)).snapshot
    }

    fun saveSnapshot(snapshot: GymDataSnapshot, now: Instant) {
        val encoded = BackupCodec.export(snapshot = snapshot, exportedAt = now, prettyPrinted = true)
        writeAtomically(snapshotFile, encoded)
    }

    fun loadMeta(): GymLocalMeta {
        val file = metaFile
        if (!file.exists()) return GymLocalMeta()
        return try {
            json.decodeFromString(GymLocalMeta.serializer(), file.readText(Charsets.UTF_8))
        } catch (_: Exception) {
            GymLocalMeta()
        }
    }

    fun saveMeta(meta: GymLocalMeta) {
        val encoded = json.encodeToString(GymLocalMeta.serializer(), meta)
        writeAtomically(metaFile, encoded)
    }

    private fun writeAtomically(target: File, content: String) {
        if (!baseDir.exists()) baseDir.mkdirs()
        val tmp = File(target.parentFile ?: baseDir, "${target.name}.tmp")
        tmp.writeText(content, Charsets.UTF_8)
        if (!tmp.renameTo(target)) {
            target.writeText(content, Charsets.UTF_8)
            tmp.delete()
        }
    }
}
