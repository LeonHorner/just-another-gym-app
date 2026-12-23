import GymCore
import SwiftUI

/// Confirmation preview shown before merging a validated versioned JSON backup by UUID.
struct BackupImportPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let preview: BackupMergePreview
    let onConfirm: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "Will be added")) {
                    LabeledContent(String(localized: "Gyms"), value: "\(preview.addedGyms.count)")
                    LabeledContent(String(localized: "Exercises"), value: "\(preview.addedExercises.count)")
                    LabeledContent(String(localized: "Variants"), value: "\(preview.addedVariants.count)")
                    LabeledContent(String(localized: "Plans"), value: "\(preview.addedPlans.count)")
                    LabeledContent(String(localized: "Sessions"), value: "\(preview.addedSessions.count)")
                }

                Section(String(localized: "Already present (skipped)")) {
                    LabeledContent(String(localized: "Total skipped"), value: "\(preview.totalSkipped)")
                }

                if !preview.warnings.isEmpty {
                    Section(String(localized: "Warnings")) {
                        ForEach(preview.warnings, id: \.self) { warning in
                            Text(warning)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "Import preview"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Import")) {
                        onConfirm()
                        dismiss()
                    }
                    .disabled(preview.totalAdditions == 0)
                }
            }
        }
    }
}
