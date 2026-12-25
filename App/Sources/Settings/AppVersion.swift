import Foundation

/// Version of the installed build, including the beta suffix that
/// `CFBundleShortVersionString` cannot contain.
enum AppVersion {
    /// For example `1.0.0-beta.2 (318)`.
    static func label(infoDictionary: [String: Any]?) -> String {
        let version =
            infoDictionary?["AppDisplayVersion"] as? String
            ?? infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "–"
        guard let build = infoDictionary?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }
}
