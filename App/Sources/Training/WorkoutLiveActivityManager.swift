import ActivityKit
import Foundation

/// One running workout Live Activity as reported by the system.
struct WorkoutLiveActivityReference: Equatable, Sendable {
    let id: String
    let sessionId: String
}

/// Access to the system's Live Activities, abstracted so tests can inject a deterministic double.
protocol WorkoutLiveActivityHosting: Sendable {
    func runningActivities() async -> [WorkoutLiveActivityReference]
    func request(sessionId: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async
    func update(id: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async
    func end(id: String) async
}

/// Production host backed by ActivityKit.
struct SystemWorkoutLiveActivityHost: WorkoutLiveActivityHosting {
    func runningActivities() async -> [WorkoutLiveActivityReference] {
        Activity<RestTimerAttributes>.activities
            .filter { $0.activityState == .active || $0.activityState == .stale }
            .map { WorkoutLiveActivityReference(id: $0.id, sessionId: $0.attributes.sessionId) }
    }

    func request(sessionId: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async
    {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(
            attributes: RestTimerAttributes(sessionId: sessionId),
            content: ActivityContent(state: state, staleDate: staleDate),
            pushType: nil
        )
    }

    func update(id: String, state: RestTimerAttributes.ContentState, staleDate: Date?) async {
        guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id })
        else { return }
        await activity.update(ActivityContent(state: state, staleDate: staleDate))
    }

    func end(id: String) async {
        guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == id })
        else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}

/// Runs all Live Activity operations one after another so that at most one activity exists at any time.
/// An operation that was superseded while waiting is skipped because the later one carries the newer state.
@MainActor
final class WorkoutLiveActivityManager {
    private let host: any WorkoutLiveActivityHosting
    private var latestOperation = 0
    private var queue: Task<Void, Never>?

    init(host: any WorkoutLiveActivityHosting) {
        self.host = host
    }

    /// Shows `state` in the single activity of `sessionId` and ends every other activity.
    func upsert(sessionId: UUID, state: RestTimerAttributes.ContentState, staleDate: Date?) {
        let host = host
        enqueue {
            let running = await host.runningActivities()
            let kept = running.first { $0.sessionId == sessionId.uuidString }
            for stray in running where stray.id != kept?.id {
                await host.end(id: stray.id)
            }
            if let kept {
                await host.update(id: kept.id, state: state, staleDate: staleDate)
            } else {
                await host.request(
                    sessionId: sessionId.uuidString,
                    state: state,
                    staleDate: staleDate
                )
            }
        }
    }

    /// Ends every workout activity, including leftovers from earlier sessions.
    func endAll() {
        let host = host
        enqueue {
            for activity in await host.runningActivities() {
                await host.end(id: activity.id)
            }
        }
    }

    func waitUntilIdle() async {
        await queue?.value
    }

    private func enqueue(_ operation: @escaping @Sendable () async -> Void) {
        latestOperation += 1
        let number = latestOperation
        let previous = queue
        queue = Task {
            await previous?.value
            guard number == latestOperation else { return }
            await operation()
        }
    }
}
