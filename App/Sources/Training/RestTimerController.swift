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
    func scheduleRestFinished(
        id: String,
        exerciseName: String,
        fireIn seconds: TimeInterval,
        settings: RestNotificationSettings
    ) async
    func cancelRestNotification(id: String) async
    /// Why iOS would not show the notification, or `nil`. Before the app has explained the
    /// notification at the first rest, a missing answer is not an obstacle.
    func obstacle(hasExplained: Bool) async -> RestNotificationObstacle?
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

    func scheduleRestFinished(
        id: String,
        exerciseName: String,
        fireIn seconds: TimeInterval,
        settings: RestNotificationSettings
    ) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard seconds > 0 else { return }

        let request = UNNotificationRequest(
            identifier: id,
            content: Self.content(exerciseName: exerciseName, settings: settings),
            trigger: UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, seconds),
                repeats: false
            )
        )
        try? await center.add(request)
    }

    static func content(
        exerciseName: String,
        settings: RestNotificationSettings
    ) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(appLocalized: "Rest finished")
        content.body =
            exerciseName.isEmpty
            ? String(appLocalized: "Time for your next set.")
            : String(appLocalized: "Next up: \(exerciseName)")
        if let fileName = settings.soundFileName {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(fileName))
        } else {
            content.sound = settings.sound == .silent ? nil : .default
        }
        return content
    }

    func cancelRestNotification(id: String) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    func obstacle(hasExplained: Bool) async -> RestNotificationObstacle? {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return Self.obstacle(status: settings.authorizationStatus, hasExplained: hasExplained)
    }

    static func obstacle(
        status: UNAuthorizationStatus,
        hasExplained: Bool
    ) -> RestNotificationObstacle? {
        switch status {
        case .denied: return .denied
        case .notDetermined: return hasExplained ? .notAsked : nil
        default: return nil
        }
    }
}

/// `@MainActor @Observable` rest timer controller using an injected clock and notification scheduler.
/// At `0:00`, the timer stays visible in `.finished` ("Rest finished") until extended or dismissed.
@MainActor
@Observable
final class RestTimerController {
    /// Longest delay after the end of a rest at which reaching `0:00` still counts as seen live in the open app.
    private static let announcementGracePeriod: TimeInterval = 2
    private static let notificationID = "at.leonhorner.justanothergymapp.restFinished"

    private let now: @Sendable () -> Date
    private let scheduler: any RestNotificationScheduling
    private let liveActivity: WorkoutLiveActivityManager
    private let localization: AppLocalization
    private var tickTask: Task<Void, Never>?
    private var activeSessionId: UUID?

    private(set) var notificationSettings: RestNotificationSettings
    private(set) var state: RestTimerState = .idle
    private(set) var remainingSeconds: Int = 0
    private(set) var lastWorkoutSnapshot: LiveActivityWorkoutSnapshot?
    private(set) var finishedAnnouncementCount: Int = 0
    var showNotificationExplanation = false
    var onStateChanged: ((RestTimerState) -> Void)?

    private var pendingStartEvent: (sessionId: UUID, context: RestTimerContext, seconds: Int)?

    init(
        now: @escaping @Sendable () -> Date = { Date() },
        scheduler: any RestNotificationScheduling = LiveRestNotificationScheduler(),
        liveActivityHost: any WorkoutLiveActivityHosting = SystemWorkoutLiveActivityHost(),
        localization: AppLocalization = .shared,
        notificationSettings: RestNotificationSettings = .stored()
    ) {
        self.notificationSettings = notificationSettings
        self.now = now
        self.scheduler = scheduler
        self.liveActivity = WorkoutLiveActivityManager(host: liveActivityHost)
        self.localization = localization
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
                state = .running(
                    context: context,
                    endDate: endDate,
                    totalSeconds: max(1, totalSeconds)
                )
                remainingSeconds = max(0, Int(ceil(remaining)))
                startTickLoop()
                Task {
                    await scheduleNotification(
                        exerciseName: context.exerciseName,
                        fireIn: remaining
                    )
                }
            }
        }
    }

    /// Applies a changed setting to the notification of a running rest. The rest itself is unchanged.
    func applyNotificationSettings(_ settings: RestNotificationSettings) {
        guard settings != notificationSettings else { return }
        notificationSettings = settings
        guard settings.isOn else {
            Task {
                await scheduler.cancelRestNotification(id: Self.notificationID)
            }
            return
        }
        if case .running(let context, let endDate, _) = state {
            let remaining = endDate.timeIntervalSince(now())
            Task {
                await scheduleNotification(exerciseName: context.exerciseName, fireIn: remaining)
            }
        }
    }

    /// Creates or updates the single persistent workout Live Activity for the active session.
    func syncWorkoutLiveActivity(sessionId: UUID, snapshot: LiveActivityWorkoutSnapshot) {
        activeSessionId = sessionId
        lastWorkoutSnapshot = snapshot
        let payload = makeContentState(for: snapshot)
        liveActivity.upsert(sessionId: sessionId, state: payload)
    }

    /// Names the exercise that is next in the pending notification after it changed during the rest, for example
    /// because one was skipped.
    func updateNextExercise(_ snapshot: LiveActivityWorkoutSnapshot) {
        guard case .running(var context, let endDate, let totalSeconds) = state,
            !snapshot.isWorkoutComplete, context.exerciseName != snapshot.exerciseName
        else { return }
        context.exerciseName = snapshot.exerciseName
        context.setLabel = snapshot.setLabel
        context.targetSummary = snapshot.targetSummary
        state = .running(context: context, endDate: endDate, totalSeconds: totalSeconds)
        let remaining = endDate.timeIntervalSince(now())
        Task {
            await scheduleNotification(exerciseName: snapshot.exerciseName, fireIn: remaining)
        }
    }

    /// Shows the Live Activity and a pending notification in the new app language. The rest itself is unchanged.
    /// `renamedExercises` maps the old names of exercises that follow the app language to the new ones.
    func applyLanguageChange(
        sessionId: UUID,
        snapshot: LiveActivityWorkoutSnapshot,
        renamedExercises: [String: String]
    ) {
        switch state {
        case .idle:
            break
        case .finished(var context):
            context.exerciseName = renamedExercises[context.exerciseName] ?? context.exerciseName
            state = .finished(context: context)
        case .running(var context, let endDate, let totalSeconds):
            context.exerciseName = renamedExercises[context.exerciseName] ?? context.exerciseName
            state = .running(context: context, endDate: endDate, totalSeconds: totalSeconds)
            let exerciseName = context.exerciseName
            let remaining = endDate.timeIntervalSince(now())
            Task {
                await scheduleNotification(exerciseName: exerciseName, fireIn: remaining)
            }
        }
        syncWorkoutLiveActivity(sessionId: sessionId, snapshot: snapshot)
    }

    /// Starts (or replaces) the rest timer for a completed set.
    /// When `suppressRest` is true (e.g., superset exercise A), any prior rest is cancelled without starting a new one.
    func handleSetRestEvent(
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

        // Without the notification there is nothing to ask for.
        if !hasRequestedPermission && notificationSettings.isOn {
            pendingStartEvent = (sessionId, context, duration)
            showNotificationExplanation = true
            onMarkPermissionRequested()
            startTimer(
                sessionId: sessionId,
                context: context,
                seconds: duration,
                requestPermission: false
            )
        } else {
            startTimer(
                sessionId: sessionId,
                context: context,
                seconds: duration,
                requestPermission: false
            )
        }
    }

    /// Called when the user confirms the one-time pre-permission explanation dialog.
    func confirmNotificationPermission() {
        showNotificationExplanation = false
        Task {
            let granted = await scheduler.requestAuthorizationIfNeeded()
            if granted, case .running(let context, let endDate, _) = state {
                let remaining = endDate.timeIntervalSince(now())
                await scheduleNotification(exerciseName: context.exerciseName, fireIn: remaining)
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
        liveActivity.upsert(sessionId: sessionId, state: contentState)
        Task {
            if requestPermission {
                _ = await scheduler.requestAuthorizationIfNeeded()
            }
            await scheduleNotification(
                exerciseName: context.exerciseName,
                fireIn: TimeInterval(clamped)
            )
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
        case .running(let context, let endDate, _) where delta > 0 && endDate <= now():
            // The rest ended while the app was suspended, and the Live Activity already shows it as finished.
            startTimer(sessionId: sessionId, context: context, seconds: delta)
        case .running(let context, let endDate, let totalSeconds):
            let newEnd = endDate.addingTimeInterval(TimeInterval(delta))
            let remaining = newEnd.timeIntervalSince(now())
            if remaining <= 0 {
                transitionToFinished(context: context, endDate: now())
            } else {
                let updatedRemaining = max(0, Int(ceil(remaining)))
                let newTotal = max(totalSeconds + delta, updatedRemaining)
                state = .running(context: context, endDate: newEnd, totalSeconds: newTotal)
                remainingSeconds = updatedRemaining
                onStateChanged?(state)
                let contentState = makeContentState(
                    for: lastWorkoutSnapshot,
                    fallbackContext: context
                )
                liveActivity.upsert(sessionId: sessionId, state: contentState)
                Task {
                    await scheduleNotification(
                        exerciseName: context.exerciseName,
                        fireIn: remaining
                    )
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
            transitionToFinished(context: context, endDate: endDate)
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
            liveActivity.upsert(sessionId: sessionId, state: makeContentState(for: snapshot))
        } else {
            liveActivity.endAll()
        }
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
        }
    }

    /// Ends the rest timer and every workout Live Activity (on workout finish/discard/reset, or when no workout
    /// is restored on launch).
    func endWorkoutLiveActivity() {
        tickTask?.cancel()
        tickTask = nil
        state = .idle
        remainingSeconds = 0
        activeSessionId = nil
        lastWorkoutSnapshot = nil
        liveActivity.endAll()
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
        }
    }

    /// Suspends until all queued Live Activity operations are done.
    func waitForLiveActivity() async {
        await liveActivity.waitUntilIdle()
    }

    private func scheduleNotification(exerciseName: String, fireIn seconds: TimeInterval) async {
        guard notificationSettings.isOn else { return }
        await scheduler.scheduleRestFinished(
            id: Self.notificationID,
            exerciseName: exerciseName,
            fireIn: seconds,
            settings: notificationSettings
        )
    }

    private func transitionToFinished(context: RestTimerContext, endDate: Date) {
        tickTask?.cancel()
        tickTask = nil
        state = .finished(context: context)
        remainingSeconds = 0
        // A rest that ended while the app was suspended was already announced by the notification.
        if now().timeIntervalSince(endDate) <= Self.announcementGracePeriod {
            finishedAnnouncementCount += 1
        }
        onStateChanged?(state)
        if let sessionId = activeSessionId {
            let contentState = makeContentState(
                for: lastWorkoutSnapshot,
                fallbackContext: context,
                overrideEndDate: now()
            )
            liveActivity.upsert(sessionId: sessionId, state: contentState)
        } else {
            liveActivity.endAll()
        }
        Task {
            await scheduler.cancelRestNotification(id: Self.notificationID)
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
        let suggestionSummary = snapshot?.suggestionSummary
        let completedSets = snapshot?.completedSets ?? 0
        let totalSets = snapshot?.totalSets ?? 0
        let canCheckOff = snapshot?.canCheckOff ?? false
        let isWorkoutComplete = snapshot?.isWorkoutComplete ?? false
        let languageCode = localization.current.code

        switch state {
        case .idle:
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                variantName: snapshot?.variantName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                suggestionSummary: suggestionSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: isWorkoutComplete ? .workoutComplete : .ready,
                endDate: nowDate,
                totalSeconds: 1,
                languageCode: languageCode
            )
        case .running(_, let endDate, let totalSeconds):
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                variantName: snapshot?.variantName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                suggestionSummary: suggestionSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: .resting,
                endDate: endDate,
                totalSeconds: max(1, totalSeconds),
                languageCode: languageCode
            )
        case .finished:
            return RestTimerAttributes.ContentState(
                exerciseName: exerciseName,
                variantName: snapshot?.variantName,
                setLabel: setLabel,
                targetSummary: targetSummary,
                suggestionSummary: suggestionSummary,
                completedSets: completedSets,
                totalSets: totalSets,
                canCheckOff: canCheckOff,
                phase: .restFinished,
                endDate: nowDate,
                totalSeconds: 1,
                languageCode: languageCode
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
}
