package at.leonhorner.justanothergymapp.health

import at.leonhorner.justanothergymapp.core.health.HealthBodyWeightImport
import at.leonhorner.justanothergymapp.core.health.HealthOutbox
import at.leonhorner.justanothergymapp.core.health.HealthRecordId
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreChange
import at.leonhorner.justanothergymapp.data.PreferenceBackend
import java.time.Duration
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json

enum class HealthProblem {
    UNSUPPORTED,
    NEEDS_INSTALL,
    DENIED,
    FAILED,
}

data class HealthSyncState(
    val enabled: Set<HealthFeature> = emptySet(),
    val problem: HealthProblem? = null,
)

/**
 * Keeps the health store in step with workouts and body weights, as far as the user turned it on.
 * Everything runs after saving in the app, so a problem here never blocks or changes a workout.
 */
class HealthSync(
    private val store: GymStore,
    private val client: HealthClient,
    private val backend: PreferenceBackend,
    private val scope: CoroutineScope,
    private val workoutTitle: (WorkoutSession) -> String,
) {
    private val _state = MutableStateFlow(HealthSyncState(enabled = storedFeatures()))
    val state: StateFlow<HealthSyncState> = _state.asStateFlow()

    private var outbox = storedOutbox()
        set(value) {
            field = value
            backend.putString(OUTBOX_KEY, Json.encodeToString(HealthOutbox.serializer(), value))
        }

    /** Writes and reads happen one after the other. */
    private val mutex = Mutex()

    init {
        store.onChange = ::handle
    }

    /**
     * Why the feature cannot be turned on right now, or `null` when its permission can be
     * requested.
     */
    fun checkAvailability(): HealthProblem? {
        val problem =
            when (client.availability()) {
                HealthAvailability.AVAILABLE -> null
                HealthAvailability.NEEDS_INSTALL -> HealthProblem.NEEDS_INSTALL
                HealthAvailability.UNSUPPORTED -> HealthProblem.UNSUPPORTED
            }
        _state.update { it.copy(problem = problem) }
        return problem
    }

    /** Turns the feature on after its permission was requested, if the user allowed it. */
    fun turnOn(feature: HealthFeature): Job = scope.launch {
        val isAllowed = attempt { feature in client.allowedFeatures() } ?: return@launch
        if (isAllowed) {
            setEnabled(_state.value.enabled + feature)
            sync().join()
        } else {
            _state.update { it.copy(problem = HealthProblem.DENIED) }
        }
    }

    /**
     * With [deletesRecords] everything that this app wrote for the feature is removed from the
     * health store.
     */
    fun turnOff(feature: HealthFeature, deletesRecords: Boolean = false) {
        val wasOn = feature in _state.value.enabled
        // A feature that was already off can still have deletions to repeat, which must not be
        // forgotten.
        fun HealthOutbox.Queue.turnedOff() =
            when {
                deletesRecords -> deletingAll()
                wasOn -> withoutOpenWork()
                else -> this
            }
        var enabled = _state.value.enabled - feature
        when (feature) {
            HealthFeature.WORKOUTS -> {
                enabled = enabled - HealthFeature.CALORIES
                outbox = outbox.copy(workouts = outbox.workouts.turnedOff())
            }
            HealthFeature.WRITE_BODY_WEIGHT ->
                outbox = outbox.copy(bodyWeights = outbox.bodyWeights.turnedOff())
            HealthFeature.CALORIES ->
                if (deletesRecords) outbox = outbox.rewritingWorkoutsWithCalories()
            HealthFeature.READ_BODY_WEIGHT -> Unit
        }
        setEnabled(enabled)
        _state.update { it.copy(problem = null) }
        if (deletesRecords) sync()
    }

    /**
     * Whether the health store has something that this app wrote for the feature, also when it is
     * off by now.
     */
    fun hasRecords(feature: HealthFeature): Boolean =
        when (feature) {
            HealthFeature.WORKOUTS -> outbox.workouts.hasRecords
            // Only a workout that still exists can be written again without them.
            HealthFeature.CALORIES ->
                store.state.value.snapshot.sessions.any { it.id in outbox.workoutsWithCalories }
            HealthFeature.WRITE_BODY_WEIGHT -> outbox.bodyWeights.hasRecords
            HealthFeature.READ_BODY_WEIGHT -> false
        }

    /**
     * Stops everything that uses the body weight. With [deletesRecords] the ones written by this
     * app are removed.
     */
    fun turnOffBodyWeight(deletesRecords: Boolean) {
        turnOff(HealthFeature.CALORIES)
        turnOff(HealthFeature.READ_BODY_WEIGHT)
        turnOff(HealthFeature.WRITE_BODY_WEIGHT, deletesRecords)
    }

    /** Repeats failed writes and reads new body weights. */
    fun sync(): Job = scope.launch {
        mutex.withLock {
            val hasDeletions =
                outbox.workouts.toDelete.isNotEmpty() || outbox.bodyWeights.toDelete.isNotEmpty()
            if (_state.value.enabled.isEmpty() && !hasDeletions || checkAvailability() != null)
                return@withLock
            // One item that cannot be written or deleted does not hold up the others.
            deleteOpenWork()
            writeOpenWork()
            attempt { readBodyWeights() }
        }
    }

    private fun handle(change: GymStoreChange) {
        val exportsWorkouts = HealthFeature.WORKOUTS in _state.value.enabled
        val exportsBodyWeights = HealthFeature.WRITE_BODY_WEIGHT in _state.value.enabled
        outbox =
            when (change) {
                is GymStoreChange.SessionSaved ->
                    if (!exportsWorkouts) return
                    else outbox.copy(workouts = outbox.workouts.saved(change.id, change.isNew))
                is GymStoreChange.SessionDeleted ->
                    if (!exportsWorkouts) return
                    else outbox.copy(workouts = outbox.workouts.deleted(change.id))
                is GymStoreChange.BodyWeightSaved ->
                    if (!exportsBodyWeights) {
                        return
                    } else {
                        outbox.copy(bodyWeights = outbox.bodyWeights.saved(change.id, change.isNew))
                    }
                is GymStoreChange.BodyWeightDeleted ->
                    outbox.copy(
                        bodyWeights =
                            if (exportsBodyWeights) outbox.bodyWeights.deleted(change.id)
                            else outbox.bodyWeights,
                        ignoredBodyWeightIds = outbox.ignoredBodyWeightIds + change.id,
                    )
                // Deleting everything in the app leaves the health data alone. The outbox still
                // knows what was written,
                // so that the user can delete it later.
                GymStoreChange.AllSessionsDeleted -> outbox
                GymStoreChange.AllDataDeleted -> {
                    setEnabled(emptySet())
                    outbox.copy(ignoredBodyWeightIds = emptySet())
                }
            }
        sync()
    }

    /**
     * Does not depend on the switches, because the user can ask for it while turning a feature off.
     */
    private suspend fun deleteOpenWork() {
        for (id in outbox.workouts.toDelete) {
            attempt {
                client.deleteWorkout(id)
                outbox = outbox.finishedDeletingWorkout(id)
            }
        }
        for (id in outbox.bodyWeights.toDelete) {
            attempt {
                client.deleteBodyWeight(id)
                outbox = outbox.copy(bodyWeights = outbox.bodyWeights.finishedDeleting(id))
            }
        }
    }

    private suspend fun writeOpenWork() {
        if (HealthFeature.WORKOUTS in _state.value.enabled) {
            for (id in outbox.workouts.toWrite) {
                writeItem(
                    id,
                    queue = { outbox.workouts },
                    current = { healthWorkout(id) },
                    write = { client.write(it) },
                    finish = {
                        outbox =
                            outbox.finishedWritingWorkout(
                                id,
                                withCalories = it.activeKilocalories != null,
                            )
                    },
                    update = { change -> outbox = outbox.copy(workouts = change(outbox.workouts)) },
                )
            }
        }
        if (HealthFeature.WRITE_BODY_WEIGHT in _state.value.enabled) {
            for (id in outbox.bodyWeights.toWrite) {
                writeItem(
                    id,
                    queue = { outbox.bodyWeights },
                    current = { bodyWeight(id) },
                    write = { client.write(it) },
                    finish = {
                        outbox = outbox.copy(bodyWeights = outbox.bodyWeights.finishedWriting(id))
                    },
                    update = { change ->
                        outbox = outbox.copy(bodyWeights = change(outbox.bodyWeights))
                    },
                )
            }
        }
    }

    /** The user can change or delete the item or turn the feature off while it is being written. */
    private suspend fun <T : Any> writeItem(
        id: UUID,
        queue: () -> HealthOutbox.Queue,
        current: () -> T?,
        write: suspend (T) -> Unit,
        finish: (T) -> Unit,
        update: ((HealthOutbox.Queue) -> HealthOutbox.Queue) -> Unit,
    ) {
        if (id !in queue().toWrite) return
        val item = current() ?: return update { it.skipping(id) }
        attempt { write(item) } ?: return
        finish(item)
        // Its deletion is already waiting.
        if (id in queue().toDelete) return
        when (current()) {
            item -> Unit
            null -> update { it.deleted(id) }
            else -> update { it.saved(id, isNew = false) }
        }
    }

    private suspend fun readBodyWeights() {
        if (HealthFeature.READ_BODY_WEIGHT !in _state.value.enabled) return
        val records = client.bodyWeights(since = store.now().minus(READ_PERIOD))
        // Lets later changes and deletions reach records from an earlier installation of the app.
        val ownIds = records.mapNotNull { HealthRecordId.bodyWeightEntryId(it.recordId) }
        outbox =
            outbox.copy(
                bodyWeights = ownIds.fold(outbox.bodyWeights) { queue, id -> queue.found(id) }
            )
        store.importBodyWeights(
            HealthBodyWeightImport.changes(
                records,
                existing = store.state.value.snapshot.bodyWeights,
                ignoredIds = outbox.ignoredBodyWeightIds,
            )
        )
    }

    private fun healthWorkout(id: UUID): HealthWorkout? {
        val snapshot = store.state.value.snapshot
        val session = snapshot.sessions.firstOrNull { it.id == id } ?: return null
        return HealthWorkout.from(
            session = session,
            title = workoutTitle(session),
            estimatesCalories = HealthFeature.CALORIES in _state.value.enabled,
            bodyWeights = snapshot.bodyWeights,
        )
    }

    /** Entries that were read from the health store are not written back. */
    private fun bodyWeight(id: UUID): BodyWeightEntry? =
        store.state.value.snapshot.bodyWeights.firstOrNull { it.id == id && it.source == null }

    private suspend fun <T> attempt(work: suspend () -> T): T? =
        try {
            work()
        } catch (e: CancellationException) {
            throw e
        } catch (e: SecurityException) {
            _state.update { it.copy(problem = HealthProblem.DENIED) }
            null
        } catch (e: Exception) {
            _state.update { it.copy(problem = HealthProblem.FAILED) }
            null
        }

    private fun setEnabled(features: Set<HealthFeature>) {
        backend.putString(FEATURES_KEY, features.joinToString(",") { it.name }.ifEmpty { null })
        _state.update { it.copy(enabled = features) }
    }

    private fun storedFeatures(): Set<HealthFeature> {
        val names = backend.getString(FEATURES_KEY).orEmpty().split(",")
        return HealthFeature.entries.filter { it.name in names }.toSet()
    }

    private fun storedOutbox(): HealthOutbox =
        backend.getString(OUTBOX_KEY)?.let {
            runCatching { Json.decodeFromString(HealthOutbox.serializer(), it) }.getOrNull()
        } ?: HealthOutbox()

    companion object {
        const val FEATURES_KEY = "health.features"
        const val OUTBOX_KEY = "health.outbox"
        private val READ_PERIOD = Duration.ofDays(365)
    }
}
