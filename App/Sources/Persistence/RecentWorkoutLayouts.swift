import Foundation
import GymCore

/// Remembers how the exercises of the last workouts were arranged, which a saved workout does not say. With it a
/// workout can be compared with its plan later. Only on this device and not part of a backup.
struct RecentWorkoutLayouts {
    static let key = "training.recentWorkoutLayouts"
    static let limit = 20

    private struct Item: Codable {
        let sessionId: UUID
        let layout: [WorkoutLayoutEntry]
    }

    let userDefaults: UserDefaults

    func layout(of sessionId: UUID) -> [WorkoutLayoutEntry] {
        items.first { $0.sessionId == sessionId }?.layout ?? []
    }

    /// An empty layout only removes what was stored for the workout.
    func set(_ layout: [WorkoutLayoutEntry], of sessionId: UUID) {
        var items = items.filter { $0.sessionId != sessionId }
        if !layout.isEmpty {
            items.append(Item(sessionId: sessionId, layout: layout))
        }
        save(items.suffix(Self.limit))
    }

    func removeAll() {
        userDefaults.removeObject(forKey: Self.key)
    }

    private var items: [Item] {
        guard let data = userDefaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([Item].self, from: data)) ?? []
    }

    private func save(_ items: ArraySlice<Item>) {
        userDefaults.set(try? JSONEncoder().encode(Array(items)), forKey: Self.key)
    }
}
