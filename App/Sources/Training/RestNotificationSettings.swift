import Foundation

/// How the notification at the end of a rest sounds.
enum RestNotificationSound: String, CaseIterable, Identifiable, Sendable {
    case standard
    case bell
    case gong
    case boxing
    case whistle
    case countdown
    case soft
    case silent
    /// The audio file in `RestNotificationSettings.customSound`.
    case custom

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .standard: return String(appLocalized: "Default")
        case .bell: return String(appLocalized: "Bell")
        case .gong: return String(appLocalized: "Gong")
        case .boxing: return String(appLocalized: "Boxing bell")
        case .whistle: return String(appLocalized: "Whistle")
        case .countdown: return String(appLocalized: "Countdown")
        case .soft: return String(appLocalized: "Soft")
        case .silent: return String(appLocalized: "Silent")
        case .custom: return String(appLocalized: "Own sound")
        }
    }

    /// The sound file in the app. `tools/rest-sounds` makes the files.
    var bundledFileName: String? {
        switch self {
        case .standard, .silent, .custom: return nil
        case .bell: return "rest_bell.wav"
        case .gong: return "rest_gong.wav"
        case .boxing: return "rest_boxing.wav"
        case .whistle: return "rest_whistle.wav"
        case .countdown: return "rest_countdown.wav"
        case .soft: return "rest_soft.wav"
        }
    }
}

/// Whether and how the end of a rest is announced while the app is not open. The rest timer, the Live Activity
/// and the feedback in the open app do not depend on it.
struct RestNotificationSettings: Equatable, Sendable {
    static let isOnKey = "app.restNotification"
    static let soundKey = "app.restNotificationSound"
    static let customFileKey = "app.restNotificationCustomFile"
    static let customTitleKey = "app.restNotificationCustomTitle"

    var isOn = true
    /// Kept while the notification is off.
    var sound = RestNotificationSound.standard
    /// Kept while another sound is chosen.
    var customSound: CustomRestSound?

    /// The sounds to choose from.
    var sounds: [RestNotificationSound] {
        RestNotificationSound.allCases.filter { $0 != .custom || customSound != nil }
    }

    /// The file to play. Without one, iOS plays its default sound or, for `.silent`, nothing.
    var soundFileName: String? {
        sound == .custom ? customSound?.fileName : sound.bundledFileName
    }

    static func stored(in userDefaults: UserDefaults = .standard) -> RestNotificationSettings {
        var customSound: CustomRestSound?
        if let fileName = userDefaults.string(forKey: customFileKey) {
            customSound = CustomRestSound(
                fileName: fileName,
                title: userDefaults.string(forKey: customTitleKey) ?? fileName
            )
        }
        return RestNotificationSettings(
            isOn: userDefaults.object(forKey: isOnKey) as? Bool ?? true,
            sound: userDefaults.string(forKey: soundKey)
                .flatMap(RestNotificationSound.init(rawValue:)) ?? .standard,
            customSound: customSound
        )
    }

    func store(in userDefaults: UserDefaults) {
        userDefaults.set(isOn, forKey: Self.isOnKey)
        userDefaults.set(sound.rawValue, forKey: Self.soundKey)
        userDefaults.set(customSound?.fileName, forKey: Self.customFileKey)
        userDefaults.set(customSound?.title, forKey: Self.customTitleKey)
    }
}

/// Why iOS would not show the notification although it is turned on.
enum RestNotificationObstacle: Equatable, Sendable {
    /// Only the settings of the iPhone can change this.
    case denied
    /// The explanation at the first rest was dismissed, so iOS was never asked.
    case notAsked
}
