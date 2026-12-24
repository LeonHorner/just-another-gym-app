import Foundation
import GymCore

/// Parts of the health integration that the user turns on one by one.
enum HealthFeature: String, CaseIterable, Sendable {
    case workouts
    case calories
    case writeBodyWeight
    case readBodyWeight
}

enum HealthProblem: Error, Equatable, Sendable {
    /// The device has no Apple Health, or the app was signed without the permission to use it.
    case unavailable
    case denied
    case failed
}

/// Access to the health store of the device. Every throwing function throws a `HealthProblem`.
protocol HealthClient: Sendable {
    var isAvailable: Bool { get }

    /// Asks the user once. Returns false when writing is not allowed. Whether reading is allowed is never
    /// revealed by Apple Health, so for that it returns true.
    func requestAccess(to feature: HealthFeature) async throws -> Bool

    /// Adds the workout or replaces the one with the same record id.
    func write(_ workout: HealthWorkout) async throws
    func deleteWorkout(sessionId: UUID) async throws

    /// Adds the entry or replaces the one written for it before.
    func write(_ entry: BodyWeightEntry) async throws
    func deleteBodyWeight(entryId: UUID) async throws

    func bodyWeights(since start: Date) async throws -> [HealthBodyWeight]
}
