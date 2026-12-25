package at.leonhorner.justanothergymapp.training

import java.io.File
import kotlinx.serialization.json.Json

/**
 * Atomic on-device JSON store preserving an in-progress workout draft across process termination.
 */
class ActiveWorkoutDraftStore(private val file: File) {
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun save(draft: ActiveWorkoutDraft) {
        val dir = file.parentFile
        if (dir != null && !dir.exists()) dir.mkdirs()
        val encoded = json.encodeToString(ActiveWorkoutDraft.serializer(), draft)
        val tmp = File(dir ?: File("."), "${file.name}.tmp")
        tmp.writeText(encoded, Charsets.UTF_8)
        if (!tmp.renameTo(file)) {
            file.writeText(encoded, Charsets.UTF_8)
            tmp.delete()
        }
    }

    fun load(): ActiveWorkoutDraft? {
        if (!file.exists()) return null
        return try {
            val draft =
                json.decodeFromString(
                    ActiveWorkoutDraft.serializer(),
                    file.readText(Charsets.UTF_8),
                )
            if (draft.version == ActiveWorkoutDraft.CURRENT_VERSION) draft else null
        } catch (_: Exception) {
            null
        }
    }

    fun clear() {
        if (file.exists()) file.delete()
    }
}
