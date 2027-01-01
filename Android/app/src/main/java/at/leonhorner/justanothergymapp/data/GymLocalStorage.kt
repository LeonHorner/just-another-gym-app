package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.WorkoutLayoutEntry
import java.io.File
import java.time.Instant
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * How the exercises of a workout were arranged, which a saved workout does not say. With it the
 * workout can be compared with its plan later. Not part of a backup.
 */
@Serializable
data class RecentWorkoutLayout(
    val sessionId: String,
    val layout: List<WorkoutLayoutEntry>,
) {
    companion object {
        const val LIMIT = 20
    }
}

@Serializable
data class GymLocalMeta(
    val version: Int = CURRENT_VERSION,
    /** Only read from files of older versions, which have no [workoutColumn]. */
    val showRIRColumn: Boolean = false,
    val workoutColumn: String? = null,
    val suggestsWeights: Boolean = true,
    val startsAtBestSet: Boolean = true,
    val lastSelectedGymId: String? = null,
    val activePlanId: String? = null,
    val hasRequestedNotificationPermission: Boolean = false,
    val localMediaByVariant: Map<String, List<String>> = emptyMap(),
    val mainImageByVariant: Map<String, MainImage> = emptyMap(),
    val offeredStandardExerciseIds: List<String> = emptyList(),
    val recentWorkoutLayouts: List<RecentWorkoutLayout> = emptyList(),
    val pinnedVariantIds: List<String> = emptyList(),
) {
    companion object {
        const val CURRENT_VERSION = 1
    }
}

/**
 * Atomic local JSON storage using `BackupCodec` for domain data (guaranteeing iOS ↔ Android
 * compatibility) and a versioned metadata file for app-only settings.
 */
class GymLocalStorage(private val baseDir: File) {
    /**
     * The file with all training data. Read from outside only to hand out a copy that cannot be
     * read.
     */
    val snapshotFile: File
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

    /**
     * Moves stored data that cannot be read out of the way, so that the app can start empty without
     * deleting it. Returns false if the file is still in place.
     */
    fun setUnreadableSnapshotAside(now: Instant): Boolean {
        val file = snapshotFile
        if (!file.exists()) return true
        return file.renameTo(File(baseDir, "gym-data-v1.unreadable-${now.epochSecond}.json"))
    }

    fun saveSnapshot(snapshot: GymDataSnapshot, now: Instant) {
        val encoded =
            BackupCodec.export(snapshot = snapshot, exportedAt = now, prettyPrinted = true)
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
