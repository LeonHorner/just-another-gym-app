import ActivityKit
import Foundation
import Observation
import UserNotifications

/// Context displayed in the in-app rest pill and Live Activity.
struct RestTimerContext: Equatable, Sendable {
    var exerciseName: String
    var setLabel: String
    var targetSummary: String
}

/// Lifecycle state of the workout rest timer.
enum RestTimerState: Equatable, Sendable {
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

    private(set) var state: RestTimerState = .idle
    private(set) var finishedAnnouncementCount: Int = 0
    var showNotificationExplanation = false

    private var pendingStartEvent: (sessionId: UUID, context: RestTimerContext, seconds: Int)?

    init(
        now: @escaping @Sendable () -> Date = { Date() },
        scheduler: any RestNotificationScheduling = LiveRestNotificationScheduler()
    ) {
        self.now = now
        self.scheduler = scheduler
    }

    var remainingSeconds: Int {
        switch state {
        case .idle, .finished:
            return 0
        case .running(_, let endDate, _):
            return max(0, Int(ceil(endDate.timeIntervalSince(now()))))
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
        let clamped = max(5, seconds)
        let endDate = now().addingTimeInterval(TimeInterval(clamped))
        state = .running(context: context, endDate: endDate, totalSeconds: clamped)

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
                existingId: currentActivityId,
                sessionId: sessionId,
                context: context,
                endDate: endDate,
                totalSeconds: clamped,
                isFinished: false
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
                let newTotal = max(totalSeconds + delta, Int(ceil(remaining)))
                state = .running(context: context, endDate: newEnd, totalSeconds: newTotal)
                Task {
                    await scheduler.scheduleRestFinished(
                        id: Self.notificationID,
                        exerciseName: context.exerciseName,
                        fireIn: remaining
                    )
                    let activityId = await Self.upsertLiveActivity(
                        existingId: currentActivityId,
                        sessionId: sessionId,
                        context: context,
                        endDate: newEnd,
                        totalSeconds: newTotal,
                        isFinished: false
                    )
                    currentActivityId = activityId
                }
            }
        }
    }

    /// Deterministic evaluation hook used by both the tick task and unit tests.
    func evaluateTick() {
        guard case .running(let context, let endDate, _) = state else { return }
        if endDate <= now() {
            transitionToFinished(context: context)
        }
    }

    func cancelAndDismiss() {
        tickTask?.cancel()
        tickTask = nil
        state = .idle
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
        finishedAnnouncementCount += 1
        let nowDate = now()
        let targetId = currentActivityId
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
            await Self.markLiveActivityFinished(id: targetId, context: context, nowDate: nowDate)
        }
    }

    private func startTickLoop() {
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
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
        context: RestTimerContext,
        endDate: Date,
        totalSeconds: Int,
        isFinished: Bool
    ) async -> String? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        let contentState = RestTimerAttributes.ContentState(
            exerciseName: context.exerciseName,
            setLabel: context.setLabel,
            targetSummary: context.targetSummary,
            endDate: endDate,
            totalSeconds: totalSeconds,
            isFinished: isFinished
        )
        let content = ActivityContent(state: contentState, staleDate: endDate.addingTimeInterval(60))
        if let existingId,
            let existing = Activity<RestTimerAttributes>.activities.first(where: { $0.id == existingId })
        {
            await existing.update(content)
            return existingId
        }
        let attributes = RestTimerAttributes(sessionId: sessionId.uuidString)
        let requested = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        return requested?.id
    }

    private nonisolated static func markLiveActivityFinished(
        id: String?,
        context: RestTimerContext,
        nowDate: Date
    ) async {
        guard let id,
            let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id })
        else { return }
        let finishedState = RestTimerAttributes.ContentState(
            exerciseName: context.exerciseName,
            setLabel: context.setLabel,
            targetSummary: context.targetSummary,
            endDate: nowDate,
            totalSeconds: 1,
            isFinished: true
        )
        await activity.update(ActivityContent(state: finishedState, staleDate: nil))
    }

    private nonisolated static func endLiveActivity(id: String?) async {
        guard let id,
            let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id })
        else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}
