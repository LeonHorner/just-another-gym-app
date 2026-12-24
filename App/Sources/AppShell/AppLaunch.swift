import Foundation
import GymCore
import Observation
import SwiftData

/// Opens the stored data when the app starts and reports whether that worked.
@MainActor
@Observable
final class AppLaunch {
    enum State {
        case ready(store: GymStore, health: HealthSync)
        /// The stored data could not be opened. `details` is the reason as the system words it.
        case failed(details: String)
    }

    /// Name of the copies of the data files, followed by the ending of each file.
    static let nameOfCopies = "just-another-gym-app-unreadable-data.store"

    private(set) var state: State

    private let storeURL: URL?
    private let userDefaults: UserDefaults
    private let draftStore: ActiveWorkoutDraftStore
    private let now: @Sendable () -> Date
    private let makeHealth: @MainActor (GymStore) -> HealthSync

    /// `storeURL` is the database file. Without it the app uses its usual place.
    init(
        storeURL: URL? = nil,
        userDefaults: UserDefaults = .standard,
        draftStore: ActiveWorkoutDraftStore = ActiveWorkoutDraftStore(),
        now: @escaping @Sendable () -> Date = { Date() },
        makeHealth: @escaping @MainActor (GymStore) -> HealthSync = { HealthSync(store: $0) }
    ) {
        self.storeURL = storeURL
        self.userDefaults = userDefaults
        self.draftStore = draftStore
        self.now = now
        self.makeHealth = makeHealth
        state = Self.open(storeURL: storeURL, userDefaults: userDefaults, now: now, makeHealth: makeHealth)
    }

    /// Tries to open the stored data again. Returns whether it is open.
    @discardableResult
    func retry() -> Bool {
        false
    }

    /// Starts with empty data instead of the data that cannot be read. Returns whether the data is open.
    @discardableResult
    func startWithEmptyData() -> Bool {
        false
    }

    /// Copies of the data files in `directory`, for sharing them or saving them elsewhere.
    func copiesOfDataFiles(in directory: URL) throws -> [URL] {
        []
    }

    private static func open(
        storeURL: URL?,
        userDefaults: UserDefaults,
        now: @escaping @Sendable () -> Date,
        makeHealth: @MainActor (GymStore) -> HealthSync
    ) -> State {
        do {
            let container = try ModelContainerFactory.makeContainer(storeURL: storeURL)
            let store = GymStore(modelContainer: container, now: now, userDefaults: userDefaults)
            let useGerman = AppFormatting.currentLanguageIsGerman()
            store.addStandardExercises(useGerman: useGerman)
            // Follows a change of the iPhone language, which restarts the app.
            store.localizeStandardExercises(useGerman: useGerman)
            return .ready(store: store, health: makeHealth(store))
        } catch {
            return .failed(details: error.localizedDescription)
        }
    }
}
