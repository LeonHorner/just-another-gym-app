import ActivityKit
import Foundation
import Observation
import UserNotifications

/// Context displayed in the in-app rest pill and Live Activity.
struct RestTimerContext: Codable, Equatable, Sendable {
    var exerciseName: String
    var setLabel: String
    var targetSummary: String
}

/// Lifecycle state of the workout rest timer.
enum RestTimerState: Codable, Equatable, Sendable {
    case idle
    case running(context: RestTimerContext, endDate: Date, totalSeconds: Int)
    case finished(context: RestTimerContext)
}

/// Protocol abstracting local notifications so tests can inject a deterministic double.
protocol RestNotificationScheduling: Sendable {
    func requestAuthorizationIfNeeded() async -> Bool
    func scheduleRestFinished(id: String, exerciseName: String, fireIn seconds: TimeInterval) async
    func cancelRestNotification(id: String) async
}

/// Production `UNUserNotificationCenter` scheduler.
struct LiveRestNotificationScheduler: RestNotificationScheduling {
    func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        default:
            return false
        }
    }

    func scheduleRestFinished(id: String, exerciseName: String, fireIn seconds: TimeInterval) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard seconds > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Rest finished")
        content.body = exerciseName.isEmpty
            ? String(localized: "Time for your next set.")
            : String(localized: "Next up: \(exerciseName)")
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancelRestNotification(id: String) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}

/// `@MainActor @Observable` rest timer controller using an injected clock and notification scheduler.
/// At `0:00`, the timer stays visible in `.finished` ("Rest finished") until extended or dismissed.
@MainActor
@Observable
final class RestTimerController {
    private static let notificationID = "at.leonhorner.justanothergymapp.restFinished"

    private let now: @Sendable () -> Date
    private let scheduler: any RestNotificationScheduling
    private var tickTask: Task<Void, Never>?
    private var currentActivityId: String?
    private var activeSessionId: UUID?

    private(set) var state: RestTimerState = .idle
    private(set) var remainingSeconds: Int = 0
    private(set) var lastWorkoutSnapshot: LiveActivityWorkoutSnapshot?
    private(set) var finishedAnnouncementCount: Int = 0
    var showNotificationExplanation = false
    var onStateChanged: ((RestTimerState) -> Void)?

    private var pendingStartEvent: (sessionId: UUID, context: RestTimerContext, seconds: Int)?

    init(
        now: @escaping @Sendable () -> Date = { Date() },
        scheduler: any RestNotificationScheduling = LiveRestNotificationScheduler()
    ) {
        self.now = now
        self.scheduler = scheduler
    }

    /// Restores a previously persisted rest timer using its absolute `endDate` timestamp.
    /// Expired running timers transition directly to `.finished` without scheduling a past alert.
    func restorePersistedState(_ persisted: RestTimerState, sessionId: UUID) {
        tickTask?.cancel()
        tickTask = nil
        activeSessionId = sessionId

        switch persisted {
        case .idle:
            state = .idle
            remainingSeconds = 0
        case .finished(let context):
            state = .finished(context: context)
            remainingSeconds = 0
        case .running(let context, let endDate, let totalSeconds):
            let remaining = endDate.timeIntervalSince(now())
            if remaining <= 0 {
                state = .finished(context: context)
                remainingSeconds = 0
            } else {
                state = .running(context: context, endDate: endDate, totalSeconds: max(1, totalSeconds))
                remainingSeconds = max(0, Int(ceil(remaining)))
                startTickLoop()
                Task {
                    await scheduler.scheduleRestFinished(
                        id: Self.notificationID,
                        exerciseName: context.exerciseName,
                        fireIn: remaining
                    )
                }
            }
        }
    }

    /// Creates or updates the single persistent workout Live Activity for the active session.
    func syncWorkoutLiveActivity(sessionId: UUID, snapshot: LiveActivityWorkoutSnapshot) {
        activeSessionId = sessionId
        lastWorkoutSnapshot = snapshot
        let payload = makeContentState(for: snapshot)
        let staleDate = payload.phase == .resting ? payload.endDate.addingTimeInterval(60) : nil
        let existingId = currentActivityId
        Task {
            let activityId = await Self.upsertLiveActivity(
                existingId: existingId,
                sessionId: sessionId,
                contentState: payload,
                staleDate: staleDate
            )
            currentActivityId = activityId
        }
    }

    /// Starts (or replaces) the rest timer for a completed working set.
    /// When `suppressRest` is true (e.g., superset exercise A), any prior rest is cancelled without starting a new one.
    func handleWorkingSetEvent(
        sessionId: UUID,
        event: CompletedSetRestEvent,
        hasRequestedPermission: Bool,
        onMarkPermissionRequested: () -> Void
    ) {
        if event.suppressRest {
            cancelAndDismiss()
            return
        }
        let duration = max(5, event.restSeconds)
        let context = RestTimerContext(
            exerciseName: event.exerciseName,
            setLabel: event.nextSetLabel,
            targetSummary: event.targetSummary
        )

        if !hasRequestedPermission {
            pendingStartEvent = (sessionId, context, duration)
            showNotificationExplanation = true
            onMarkPermissionRequested()
            startTimer(sessionId: sessionId, context: context, seconds: duration, requestPermission: false)
        } else {
            startTimer(sessionId: sessionId, context: context, seconds: duration, requestPermission: false)
        }
    }

    /// Called when the user confirms the one-time pre-permission explanation dialog.
    func confirmNotificationPermission() {
        showNotificationExplanation = false
        Task {
            let granted = await scheduler.requestAuthorizationIfNeeded()
            if granted, case .running(let context, let endDate, _) = state {
                let remaining = endDate.timeIntervalSince(now())
                await scheduler.scheduleRestFinished(
                    id: Self.notificationID,
                    exerciseName: context.exerciseName,
                    fireIn: remaining
                )
            }
            pendingStartEvent = nil
        }
    }

    func dismissNotificationExplanation() {
        showNotificationExplanation = false
        pendingStartEvent = nil
    }

    func startTimer(
        sessionId: UUID,
        context: RestTimerContext,
        seconds: Int,
        requestPermission: Bool = false
    ) {
        tickTask?.cancel()
        activeSessionId = sessionId
        let clamped = max(5, seconds)
        let endDate = now().addingTimeInterval(TimeInterval(clamped))
        state = .running(context: context, endDate: endDate, totalSeconds: clamped)
        remainingSeconds = clamped
        onStateChanged?(state)

        let contentState = makeContentState(for: lastWorkoutSnapshot, fallbackContext: context)
        let existingId = currentActivityId
        Task {
            if requestPermission {
                _ = await scheduler.requestAuthorizationIfNeeded()
            }
            await scheduler.scheduleRestFinished(
                id: Self.notificationID,
                exerciseName: context.exerciseName,
                fireIn: TimeInterval(clamped)
            )
            let activityId = await Self.upsertLiveActivity(
                existingId: existingId,
                sessionId: sessionId,
                contentState: contentState,
                staleDate: endDate.addingTimeInterval(60)
            )
            currentActivityId = activityId
        }

        startTickLoop()
    }

    /// Adjusts the active timer by `delta` seconds (works both while running and while in `.finished`).
    func adjust(by delta: Int, sessionId: UUID) {
        switch state {
        case .idle:
            return
        case .finished(let context):
            guard delta > 0 else { return }
            startTimer(sessionId: sessionId, context: context, seconds: delta)
        case .running(let context, let endDate, let totalSeconds):
            let newEnd = endDate.addingTimeInterval(TimeInterval(delta))
            let remaining = newEnd.timeIntervalSince(now())
            if remaining <= 0 {
                transitionToFinished(context: context)
            } else {
                let updatedRemaining = max(0, Int(ceil(remaining)))
                let newTotal = max(totalSeconds + delta, updatedRemaining)
                state = .running(context: context, endDate: newEnd, totalSeconds: newTotal)
                remainingSeconds = updatedRemaining
                onStateChanged?(state)
                let contentState = makeContentState(for: lastWorkoutSnapshot, fallbackContext: context)
                let existingId = currentActivityId
                Task {
                    await scheduler.scheduleRestFinished(
                        id: Self.notificationID,
                        exerciseName: context.exerciseName,
                        fireIn: remaining
                    )
                    let activityId = await Self.upsertLiveActivity(
                        existingId: existingId,
                        sessionId: sessionId,
                        contentState: contentState,
                        staleDate: newEnd.addingTimeInterval(60)
                    )
                    currentActivityId = activityId
                }
            }
        }
    }

    /// Deterministic evaluation hook used by both the tick task and unit tests.
    func evaluateTick() {
        guard case .running(let context, let endDate, _) = state else { return }
        let updated = max(0, Int(ceil(endDate.timeIntervalSince(now()))))
        if updated != remainingSeconds {
            remainingSeconds = updated
        }
        if endDate <= now() {
            transitionToFinished(context: context)
        }
    }

    /// Cancels/skips the active rest timer. When a workout session is still active,
    /// keeps the Live Activity visible in `.ready` / `.workoutComplete` instead of dismissing it.
    func cancelAndDismiss() {
        tickTask?.cancel()
        tickTask = nil
        state = .idle
        remainingSeconds = 0
        onStateChanged?(state)

        if let sessionId = activeSessionId, let snapshot = lastWorkoutSnapshot {
            let contentState = makeContentState(for: snapshot)
            let existingId = currentActivityId
            Task {
                await scheduler.cancelRestNotification(id: Self.notificationID)
                let activityId = await Self.upsertLiveActivity(
                    existingId: existingId,
                    sessionId: sessionId,
                    contentState: contentState,
                    staleDate: nil
                )
                currentActivityId = activityId
            }
        } else {
            let targetId = currentActivityId
            currentActivityId = nil
            Task {
                await scheduler.cancelRestNotification(id: Self.notificationID)
                await Self.endLiveActivity(id: targetId)
            }
        }
    }

    /// Ends both the rest timer and the persistent workout Live Activity (on workout finish/discard/reset).
    func endWorkoutLiveActivity() {
        tickTask?.cancel()
        tickTask = nil
        state = .idle
        remainingSeconds = 0
        activeSessionId = nil
        lastWorkoutSnapshot = nil
        let targetId = currentActivityId
        currentActivityId = nil
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
            await Self.endLiveActivity(id: targetId)
        }
    }

    private func transitionToFinished(context: RestTimerContext) {
        tickTask?.cancel()
        tickTask = nil
        state = .finished(context: context)
        remainingSeconds = 0
        finishedAnnouncementCount += 1
        onStateChanged?(state)
        let nowDate = now()
        let targetId = currentActivityId
        let contentState = makeContentState(for: lastWorkoutSnapshot, fallbackContext: context, overrideEndDate: nowDate)
        let sessionId = activeSessionId
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
            if let sessionId {
                let activityId = await Self.upsertLiveActivity(
                    existingId: targetId,
                    sessionId: sessionId,
                    contentState: contentState,
                    staleDate: nil
                )
                currentActivityId = activityId
            } else {
                await Self.endLiveActivity(id: targetId)
            }
        }
    }

    private func makeContentState(
        for snapshot: LiveActivityWorkoutSnapshot?,
        fallbackContext: RestTimerContext? = nil,
        overrideEndDate: Date? = nil
    ) -> RestTimerAttributes.ContentState {
        let nowDate = overrideEndDate ?? now()
        let exerciseName = snapshot?.exerciseName ?? fallbackContext?.exerciseName ?? ""
        let setLabel = snapshot?.setLabel ?? fallbackContext?.setLabel ?? ""
        let targetSummary = snapshot?.targetSummary ?? fallbackContext?.targetSummary ?? ""
        let completedSets = snapshot?.completedSets ?? 0
        let totalSets = snapshot?.totalSets ?? 0
        let canCheckOff = snapshot?.canCheckOff ?? false
        let isWorkoutComplete = snapshot?.isWorkoutComplete ?? false

        switch state {
        case .idle:
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: isWorkoutComplete ? .workoutComplete : .ready,
                endDate: nowDate,
                totalSeconds: 1
            )
        case .running(_, let endDate, let totalSeconds):
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: .resting,
                endDate: endDate,
                totalSeconds: max(1, totalSeconds)
            )
        case .finished:
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: .restFinished,
                endDate: nowDate,
                totalSeconds: 1
            )
        }
    }

    private func startTickLoop() {
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                self.evaluateTick()
                if case .running = self.state {
                    continue
                } else {
                    break
                }
            }
        }
    }

    private nonisolated static func upsertLiveActivity(
        existingId: String?,
        sessionId: UUID,
        contentState: RestTimerAttributes.ContentState,
        staleDate: Date?
    ) async -> String? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        let content = ActivityContent(state: contentState, staleDate: staleDate)
        if let existingId,
            let existing = Activity<RestTimerAttributes>.activities.first(where: { $0.id == existingId })
        {
            await existing.update(content)
            return existingId
        }
        if let matching = Activity<RestTimerAttributes>.activities.first(where: { $0.attributes.sessionId == sessionId.uuidString }) {
            await matching.update(content)
            return matching.id
        }
        let attributes = RestTimerAttributes(sessionId: sessionId.uuidString)
        let requested = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        return requested?.id
    }

    private nonisolated static func endLiveActivity(id: String?) async {
        if let id,
            let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id })
        {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        for activity in Activity<RestTimerAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
