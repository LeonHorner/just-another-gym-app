import Foundation
import GymCore
import Observation
import SwiftData

/// Opens the stored data when the app starts. If that fails the app keeps running, so that the user can try
/// again, take a copy of the data files or start with empty data. The files are never deleted.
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
        state = Self.open(
            storeURL: storeURL,
            userDefaults: userDefaults,
            now: now,
            makeHealth: makeHealth
        )
    }

    private var isOpen: Bool {
        if case .ready = state { return true }
        return false
    }

    private var storeFiles: StoreFiles {
        StoreFiles(database: storeURL ?? ModelContainerFactory.defaultStoreURL)
    }

    /// Tries to open the stored data again, for a problem that can pass, such as a full disk. Returns whether
    /// the data is open.
    @discardableResult
    func retry() -> Bool {
        guard !isOpen else { return true }
        state = Self.open(
            storeURL: storeURL,
            userDefaults: userDefaults,
            now: now,
            makeHealth: makeHealth
        )
        return isOpen
    }

    /// Sets the data that cannot be read aside and starts with empty data. Does nothing while the data can be
    /// read. Returns whether the data is open.
    @discardableResult
    func startWithEmptyData() -> Bool {
        guard !isOpen else { return true }
        let date = now()
        do {
            try storeFiles.setAside(at: date)
        } catch {
            return false
        }
        // Both describe the data that is no longer used: the running workout and the standard exercises that
        // were already added to it.
        draftStore.setAside(at: date)
        OfferedStandardExercises(userDefaults: userDefaults).reset()
        RecentWorkoutLayouts(userDefaults: userDefaults).removeAll()
        return retry()
    }

    /// Copies of the data files in `directory`, for sharing them or saving them elsewhere.
    func copiesOfDataFiles(in directory: URL) throws -> [URL] {
        try storeFiles.copies(in: directory, named: Self.nameOfCopies)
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
