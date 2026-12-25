package at.leonhorner.justanothergymapp.training

import java.time.Duration
import java.time.Instant
import kotlin.math.ceil
import kotlin.math.max
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class RestTimerSnapshot(
    val state: RestTimerState = RestTimerState.Idle,
    val remainingSeconds: Int = 0,
    val finishedAnnouncementCount: Int = 0,
)

/**
 * Timestamp-based rest timer controller matching iOS `RestTimerController`. Ticks smoothly every
 * 250ms while active and stays visible in `Finished` until extended or dismissed.
 */
class RestTimerController(
    private val now: () -> Instant = { Instant.now() },
    private val scope: CoroutineScope =
        CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
) {
    private val _snapshot = MutableStateFlow(RestTimerSnapshot())
    val snapshot: StateFlow<RestTimerSnapshot> = _snapshot.asStateFlow()

    var onStateChanged: ((RestTimerState) -> Unit)? = null
    private var tickJob: Job? = null

    fun restorePersistedState(persisted: RestTimerState) {
        tickJob?.cancel()
        tickJob = null
        when (persisted) {
            is RestTimerState.Idle -> {
                _snapshot.value =
                    RestTimerSnapshot(state = RestTimerState.Idle, remainingSeconds = 0)
            }
            is RestTimerState.Finished -> {
                _snapshot.value = RestTimerSnapshot(state = persisted, remainingSeconds = 0)
            }
            is RestTimerState.Running -> {
                val remainingMillis = Duration.between(now(), persisted.endTime).toMillis()
                if (remainingMillis <= 0L) {
                    _snapshot.value =
                        RestTimerSnapshot(
                            state = RestTimerState.Finished(persisted.context),
                            remainingSeconds = 0,
                        )
                } else {
                    val remainingSecs = ceil(remainingMillis / 1000.0).toInt().coerceAtLeast(0)
                    _snapshot.value =
                        RestTimerSnapshot(
                            state = persisted.copy(totalSeconds = max(1, persisted.totalSeconds)),
                            remainingSeconds = remainingSecs,
                        )
                    startTickLoop()
                }
            }
        }
    }

    fun startTimer(context: RestTimerContext, seconds: Int) {
        tickJob?.cancel()
        val clamped = max(5, seconds)
        val endTime = now().plusSeconds(clamped.toLong())
        val nextState =
            RestTimerState.Running(context = context, endTime = endTime, totalSeconds = clamped)
        _snapshot.value = _snapshot.value.copy(state = nextState, remainingSeconds = clamped)
        onStateChanged?.invoke(nextState)
        startTickLoop()
    }

    fun adjust(deltaSeconds: Int) {
        when (val current = _snapshot.value.state) {
            is RestTimerState.Idle -> return
            is RestTimerState.Finished -> {
                if (deltaSeconds > 0) startTimer(current.context, deltaSeconds)
            }
            is RestTimerState.Running -> {
                val newEnd = current.endTime.plusSeconds(deltaSeconds.toLong())
                val remainingMillis = Duration.between(now(), newEnd).toMillis()
                if (remainingMillis <= 0L) {
                    transitionToFinished(current.context)
                } else {
                    val remainingSecs = ceil(remainingMillis / 1000.0).toInt().coerceAtLeast(0)
                    val newTotal = max(current.totalSeconds + deltaSeconds, remainingSecs)
                    val nextState = current.copy(endTime = newEnd, totalSeconds = newTotal)
                    _snapshot.value =
                        _snapshot.value.copy(state = nextState, remainingSeconds = remainingSecs)
                    onStateChanged?.invoke(nextState)
                }
            }
        }
    }

    fun evaluateTick() {
        val current = _snapshot.value.state as? RestTimerState.Running ?: return
        val remainingMillis = Duration.between(now(), current.endTime).toMillis()
        if (remainingMillis <= 0L) {
            transitionToFinished(current.context)
        } else {
            val updated = ceil(remainingMillis / 1000.0).toInt().coerceAtLeast(0)
            if (updated != _snapshot.value.remainingSeconds) {
                _snapshot.value = _snapshot.value.copy(remainingSeconds = updated)
            }
        }
    }

    fun cancelAndDismiss() {
        tickJob?.cancel()
        tickJob = null
        val nextState = RestTimerState.Idle
        _snapshot.value = _snapshot.value.copy(state = nextState, remainingSeconds = 0)
        onStateChanged?.invoke(nextState)
    }

    fun endWorkout() {
        tickJob?.cancel()
        tickJob = null
        _snapshot.value = RestTimerSnapshot(state = RestTimerState.Idle, remainingSeconds = 0)
    }

    private fun transitionToFinished(context: RestTimerContext) {
        tickJob?.cancel()
        tickJob = null
        val nextState = RestTimerState.Finished(context)
        _snapshot.value =
            _snapshot.value.copy(
                state = nextState,
                remainingSeconds = 0,
                finishedAnnouncementCount = _snapshot.value.finishedAnnouncementCount + 1,
            )
        onStateChanged?.invoke(nextState)
    }

    private fun startTickLoop() {
        tickJob = scope.launch {
            while (true) {
                delay(250L)
                evaluateTick()
                if (_snapshot.value.state !is RestTimerState.Running) break
            }
        }
    }
}
