/// The export and backup format implemented by this version of GymCore.
///
/// The format is defined in `spec/export.schema.json`; a test checks that the
/// version here matches the schema.
public enum ExportFormat {
    /// Current value of `formatVersion` written by exports.
    public static let currentVersion = 1
}
