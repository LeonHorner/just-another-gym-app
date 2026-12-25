import Foundation
import GymCore
import HealthKit

/// `HealthClient` for Apple Health, which keeps the records on the device.
struct HealthKitClient: HealthClient {
    private let store = HKHealthStore()
    private let energyType = HKQuantityType(.activeEnergyBurned)
    private let weightType = HKQuantityType(.bodyMass)

    var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestAccess(to feature: HealthFeature) async throws -> Bool {
        let writtenType: HKSampleType? =
            switch feature {
            case .workouts: HKObjectType.workoutType()
            case .calories: energyType
            case .writeBodyWeight: weightType
            case .readBodyWeight: nil
            }
        do {
            // Asking later for one direction only makes Apple Health forget the other one, so both parts of the
            // body weight are asked for together.
            let isBodyWeight = feature == .writeBodyWeight || feature == .readBodyWeight
            try await store.requestAuthorization(
                toShare: isBodyWeight ? [weightType] : writtenType.map { [$0] } ?? [],
                read: isBodyWeight ? [weightType] : []
            )
        } catch {
            // Fails without asking when the app was signed without the HealthKit entitlement.
            throw HealthProblem.unavailable
        }
        return writtenType.map { store.authorizationStatus(for: $0) == .sharingAuthorized } ?? true
    }

    func write(_ workout: HealthWorkout) async throws {
        try await perform {
            // A saved workout cannot be changed, so a new version replaces the old one.
            try await deleteWorkout(recordId: workout.recordId)

            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .traditionalStrengthTraining
            configuration.locationType = .indoor
            let builder = HKWorkoutBuilder(
                healthStore: store,
                configuration: configuration,
                device: .local()
            )
            try await builder.beginCollection(at: workout.start)
            var metadata = recordMetadata(workout.recordId)
            metadata[HKMetadataKeyWorkoutBrandName] = workout.title
            try await builder.addMetadata(metadata)
            if let kilocalories = workout.activeKilocalories {
                var energyMetadata = recordMetadata(caloriesId(workout.recordId))
                // Marks the value as not measured by a device.
                energyMetadata[HKMetadataKeyWasUserEntered] = true
                let energy = HKQuantitySample(
                    type: energyType,
                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: Double(kilocalories)),
                    start: workout.start,
                    end: workout.end,
                    metadata: energyMetadata
                )
                try await builder.addSamples([energy])
            }
            try await builder.endCollection(at: workout.end)
            _ = try await builder.finishWorkout()
        }
    }

    func deleteWorkout(sessionId: UUID) async throws {
        try await perform { try await deleteWorkout(recordId: HealthRecordId.workout(sessionId)) }
    }

    private func deleteWorkout(recordId: String) async throws {
        try await delete(HKObjectType.workoutType(), recordId: recordId)
        // Without this permission the app has never written calories, or can no longer change them.
        if store.authorizationStatus(for: energyType) == .sharingAuthorized {
            try await delete(energyType, recordId: caloriesId(recordId))
        }
    }

    func write(_ entry: BodyWeightEntry) async throws {
        try await perform {
            let recordId = HealthRecordId.bodyWeight(entry.id)
            try await delete(weightType, recordId: recordId)
            var metadata = recordMetadata(recordId)
            metadata[HKMetadataKeyWasUserEntered] = true
            let sample = HKQuantitySample(
                type: weightType,
                quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: entry.weight),
                start: entry.measuredAt,
                end: entry.measuredAt,
                metadata: metadata
            )
            try await store.save(sample)
        }
    }

    func deleteBodyWeight(entryId: UUID) async throws {
        try await perform {
            try await delete(weightType, recordId: HealthRecordId.bodyWeight(entryId))
        }
    }

    func bodyWeights(since start: Date) async throws -> [HealthBodyWeight] {
        try await perform {
            let query = HKSampleQueryDescriptor(
                predicates: [
                    .quantitySample(
                        type: weightType,
                        predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
                    )
                ],
                sortDescriptors: [SortDescriptor(\.startDate)]
            )
            return try await query.result(for: store).map { sample in
                HealthBodyWeight(
                    id: sample.uuid,
                    recordId: sample.metadata?[HKMetadataKeySyncIdentifier] as? String,
                    measuredAt: sample.startDate,
                    weight: sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                )
            }
        }
    }

    /// Only finds records of this app, because no other app can be changed.
    private func delete(_ type: HKObjectType, recordId: String) async throws {
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeySyncIdentifier,
            operatorType: .equalTo,
            value: recordId
        )
        do {
            _ = try await store.deleteObjects(of: type, predicate: predicate)
        } catch let error as HKError where error.code == .errorNoData {
            // Nothing was written before.
        }
    }

    /// Apple Health keeps only the newest version of a record with the same identifier.
    private func recordMetadata(_ recordId: String) -> [String: Any] {
        [
            HKMetadataKeySyncIdentifier: recordId,
            HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970),
        ]
    }

    private func caloriesId(_ workoutRecordId: String) -> String {
        "\(workoutRecordId).calories"
    }

    private func perform<T: Sendable>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch let error as HKError
            where error.code == .errorAuthorizationDenied
            || error.code == .errorAuthorizationNotDetermined
        {
            throw HealthProblem.denied
        } catch {
            throw HealthProblem.failed
        }
    }
}
