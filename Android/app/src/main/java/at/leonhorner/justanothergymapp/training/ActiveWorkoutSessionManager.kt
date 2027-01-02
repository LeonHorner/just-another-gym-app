package at.leonhorner.justanothergymapp.training

import android.content.Context
import android.os.Build
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

sealed class PendingWorkoutStart {
    data class PlanDay(val planVersionId: UUID, val day: TrainingDay, val gymId: UUID?) :
        PendingWorkoutStart()

    data class Free(val gymId: UUID?, val title: String) : PendingWorkoutStart()

    data class Planned(val workout: PlannedWorkout, val gymId: UUID?) : PendingWorkoutStart()
}

/**
 * Coordinates the single active workout controller, rest timer, draft persistence, and persistent
 * Foreground Service notification across Activity recreations and process kills.
 */
class ActiveWorkoutSessionManager(
    private val context: Context,
    private val store: GymStore,
    private val draftStore: ActiveWorkoutDraftStore,
    private val restNotification: () -> RestNotificationSettings = { RestNotificationSettings() },
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    val restTimer = RestTimerController(now = store.now, scope = scope)

    private val _activeController = MutableStateFlow<ActiveWorkoutController?>(null)
    val activeController: StateFlow<ActiveWorkoutController?> = _activeController.asStateFlow()

    private val _isWorkoutScreenOpen = MutableStateFlow(false)
    val isWorkoutScreenOpen: StateFlow<Boolean> = _isWorkoutScreenOpen.asStateFlow()

    private val _pendingStart = MutableStateFlow<PendingWorkoutStart?>(null)
    val pendingStart: StateFlow<PendingWorkoutStart?> = _pendingStart.asStateFlow()

    private val _showNotificationRationale = MutableStateFlow(false)
    val showNotificationRationale: StateFlow<Boolean> = _showNotificationRationale.asStateFlow()

    private val _completedWorkout = MutableStateFlow<CompletedWorkout?>(null)

    /** The workout that was just saved, until its summary is closed. */
    val completedWorkout: StateFlow<CompletedWorkout?> = _completedWorkout.asStateFlow()

    private val _restFinishedInAppCount = MutableStateFlow(0)

    /**
     * Counts rests that ended while the app was open. Those are signaled in the app instead of by
     * an alert.
     */
    val restFinishedInAppCount: StateFlow<Int> = _restFinishedInAppCount.asStateFlow()

    private var isAppInForeground = false
    private var watchJob: kotlinx.coroutines.Job? = null
    private var lastFinishedCount = 0

    init {
        restoreIfPresent()
        scope.launch {
            var lastReset = store.state.value.dataResetCount
            fun suggestionSettings(state: GymStoreState) =
                state.suggestsWeights to state.progressionOptions
            var lastSettings = suggestionSettings(store.state.value)
            store.state.collect { storeState ->
                if (suggestionSettings(storeState) != lastSettings) {
                    lastSettings = suggestionSettings(storeState)
                    _activeController.value?.applySuggestionSetting(store)
                }
                if (storeState.dataResetCount != lastReset) {
                    lastReset = storeState.dataResetCount
                    clearActiveSession()
                }
            }
        }
    }

    fun requestStart(request: PendingWorkoutStart) {
        if (_activeController.value != null) {
            _pendingStart.value = request
        } else {
            launch(request)
        }
    }

    fun dismissPendingStart() {
        _pendingStart.value = null
    }

    fun resumeCurrentWorkout() {
        _pendingStart.value = null
        if (_activeController.value != null) {
            _isWorkoutScreenOpen.value = true
        }
    }

    fun replaceWithPendingStart() {
        val request = _pendingStart.value ?: return
        _pendingStart.value = null
        clearActiveSession()
        launch(request)
    }

    fun openWorkoutScreen() {
        if (_activeController.value != null) {
            _isWorkoutScreenOpen.value = true
        }
    }

    fun minimizeWorkout() {
        _isWorkoutScreenOpen.value = false
        persistDraft()
    }

    /** The workout stays active when it cannot be stored. The app shows the error of the store. */
    fun finishWorkout() {
        val controller = _activeController.value ?: return
        val session = controller.saveSession(store) ?: return
        clearActiveSession()
        _completedWorkout.value =
            CompletedWorkout.from(
                session = session,
                title = controller.state.value.title,
                snapshot = store.state.value.snapshot,
                planUpdate = store.planUpdate(session),
            )
    }

    fun dismissCompletedWorkout() {
        _completedWorkout.value = null
    }

    fun discardWorkout() {
        clearActiveSession()
    }

    fun dismissNotificationRationale() {
        _showNotificationRationale.value = false
    }

    fun onAppResumed() {
        isAppInForeground = true
        restTimer.evaluateTick()
    }

    fun onAppBackgrounded() {
        isAppInForeground = false
        persistDraft()
    }

    /** Updates the texts of the running workout that were written in the previous app language. */
    fun applyLanguageChange(freeWorkoutTitle: String) {
        val controller = _activeController.value ?: return
        controller.applyLanguageChange(freeWorkoutTitle)
        persistDraft()
        syncNotificationNow()
    }

    fun syncNotificationNow() {
        val controller = _activeController.value ?: return
        val timerSnap = restTimer.snapshot.value
        val hasNewlyFinished = timerSnap.finishedAnnouncementCount > lastFinishedCount
        lastFinishedCount = timerSnap.finishedAnnouncementCount
        if (hasNewlyFinished && isAppInForeground) _restFinishedInAppCount.value += 1
        val notifSnap = controller.currentNotificationSnapshot(store)
        WorkoutNotificationService.update(
            context,
            notifSnap,
            timerSnap.state,
            finishedAlert =
                restNotification().takeIf {
                    it.isOn && hasNewlyFinished && !isAppInForeground
                },
        )
    }

    /**
     * Starts a rest with the duration of the current exercise, for example after one was skipped.
     */
    fun startManualRest() {
        _activeController.value?.manualRestEvent(store)?.let(::startRest)
    }

    private fun startRest(event: CompletedSetRestEvent) {
        // Before Android 13 notifications need no permission, so there is nothing to ask for.
        val needsPermission = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        if (needsPermission && !store.state.value.hasRequestedNotificationPermission) {
            store.markNotificationPermissionRequested()
            _showNotificationRationale.value = true
        }
        restTimer.startTimer(
            context =
                RestTimerContext(
                    exerciseName = event.exerciseName,
                    setLabel = event.nextSetLabel,
                    targetSummary = event.targetSummary,
                ),
            seconds = event.restSeconds,
        )
    }

    private fun launch(request: PendingWorkoutStart) {
        val controller =
            when (request) {
                is PendingWorkoutStart.PlanDay ->
                    ActiveWorkoutController.startPlanDay(
                        request.day,
                        request.planVersionId,
                        request.gymId,
                        store,
                    )
                is PendingWorkoutStart.Free ->
                    ActiveWorkoutController.startFreeWorkout(request.title, request.gymId, store)
                is PendingWorkoutStart.Planned ->
                    ActiveWorkoutController.startPlannedWorkout(
                        request.workout,
                        request.gymId,
                        store,
                    )
            }
        attach(controller)
        _activeController.value = controller
        _isWorkoutScreenOpen.value = true
        persistDraft()
        syncNotificationNow()
    }

    private fun restoreIfPresent() {
        if (_activeController.value != null) return
        val draft = draftStore.load() ?: return
        val controller = ActiveWorkoutController.restore(draft, now = store.now)
        restTimer.restorePersistedState(draft.restTimerState)
        attach(controller)
        _activeController.value = controller
        _isWorkoutScreenOpen.value = true
        persistDraft()
        syncNotificationNow()
    }

    private fun attach(controller: ActiveWorkoutController) {
        watchJob?.cancel()
        restTimer.onStateChanged = { _ ->
            persistDraft()
            syncNotificationNow()
        }

        controller.onSetRestEvent = { event ->
            syncNotificationNow()
            if (event.suppressRest) {
                restTimer.cancelAndDismiss()
            } else {
                startRest(event)
            }
        }

        WorkoutNotificationBridge.onExtendRest = { seconds ->
            restTimer.adjust(seconds)
            persistDraft()
        }
        WorkoutNotificationBridge.onSkipRest = {
            restTimer.cancelAndDismiss()
            syncNotificationNow()
            persistDraft()
        }
        WorkoutNotificationBridge.onDismissRestFinished = {
            restTimer.cancelAndDismiss()
            syncNotificationNow()
            persistDraft()
        }
        WorkoutNotificationBridge.onCheckOffCurrentSet = {
            controller.checkOffCurrentSetFromNotification(store)
            syncNotificationNow()
            persistDraft()
        }
        WorkoutNotificationBridge.onUseSuggestion = {
            controller.useSuggestionFromNotification(store)
            syncNotificationNow()
            persistDraft()
        }

        watchJob = scope.launch {
            controller.state.collect {
                persistDraft()
                syncNotificationNow()
            }
        }
    }

    private fun persistDraft() {
        val controller = _activeController.value ?: return
        draftStore.save(controller.makeDraft(restTimer.snapshot.value.state))
    }

    private fun clearActiveSession() {
        watchJob?.cancel()
        watchJob = null
        restTimer.onStateChanged = null
        WorkoutNotificationBridge.clear()
        draftStore.clear()
        restTimer.endWorkout()
        WorkoutNotificationService.stop(context)
        _activeController.value = null
        _isWorkoutScreenOpen.value = false
    }
}
