import GymCore
import SwiftUI

/// Confirmation preview shown before merging a validated versioned JSON backup by UUID.
struct BackupImportPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let preview: BackupMergePreview
    /// The photos and videos of the backup, or nil for a backup without them.
    var media: UnpackedMediaBackup?
    let onConfirm: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section(String(appLocalized: "Will be added")) {
                    LabeledContent(
                        String(appLocalized: "Gyms"),
                        value: "\(preview.addedGyms.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Exercises"),
                        value: "\(preview.addedExercises.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Variants"),
                        value: "\(preview.addedVariants.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Plans"),
                        value: "\(preview.addedPlans.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Sessions"),
                        value: "\(preview.addedSessions.count)"
                    )
                    LabeledContent(
                        String(appLocalized: "Body weight"),
                        value: "\(preview.addedBodyWeights.count)"
                    )
                    if let media {
                        LabeledContent(
                            String(appLocalized: "Photos and videos"),
                            value: "\(media.files.count)"
                        )
                    }
                }

                Section(String(appLocalized: "Already present (skipped)")) {
                    LabeledContent(
                        String(appLocalized: "Total skipped"),
                        value: "\(preview.totalSkipped + (media?.skippedCount ?? 0))"
                    )
                }

                if !preview.warnings.isEmpty {
                    Section(String(appLocalized: "Warnings")) {
                        ForEach(preview.warnings, id: \.self) { warning in
                            Text(warning)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
            }
            .navigationTitle(String(appLocalized: "Import preview"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Import")) {
                        onConfirm()
                        dismiss()
                    }
                    .disabled(preview.totalAdditions == 0 && media?.files.isEmpty != false)
                }
            }
        }
    }
}
