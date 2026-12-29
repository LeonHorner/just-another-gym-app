import Foundation

/// How the notification at the end of a rest sounds.
enum RestNotificationSound: String, CaseIterable, Identifiable, Sendable {
    case standard
    case silent

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .standard: return String(appLocalized: "Default")
        case .silent: return String(appLocalized: "Silent")
        }
    }
}

/// Whether and how the end of a rest is announced while the app is not open. The rest timer, the Live Activity
/// and the feedback in the open app do not depend on it.
struct RestNotificationSettings: Equatable, Sendable {
    static let isOnKey = "app.restNotification"
    static let soundKey = "app.restNotificationSound"

    var isOn = true
    /// Kept while the notification is off.
    var sound = RestNotificationSound.standard

    static func stored(in userDefaults: UserDefaults = .standard) -> RestNotificationSettings {
        RestNotificationSettings(
            isOn: userDefaults.object(forKey: isOnKey) as? Bool ?? true,
            sound: userDefaults.string(forKey: soundKey)
                .flatMap(RestNotificationSound.init(rawValue:)) ?? .standard
        )
    }

    func store(in userDefaults: UserDefaults) {
        userDefaults.set(isOn, forKey: Self.isOnKey)
        userDefaults.set(sound.rawValue, forKey: Self.soundKey)
    }
}

/// Why iOS would not show the notification although it is turned on.
enum RestNotificationObstacle: Equatable, Sendable {
    /// Only the settings of the iPhone can change this.
    case denied
    /// The explanation at the first rest was dismissed, so iOS was never asked.
    case notAsked
}
