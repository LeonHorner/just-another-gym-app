import GymCore
import SwiftUI

/// Combines variants that stand for the same machine, which leaves one variant with one history.
struct MergeVariantsSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isWorkoutRunning) private var isWorkoutRunning

    let exerciseId: UUID

    @State private var selectedIds: Set<UUID> = []
    @State private var name = ""
    /// Variant whose weights and settings stay, or nil for the one trained last.
    @State private var chosenKeptId: UUID?
    @State private var showConfirmation = false

    private var candidates: [Variant] {
        store.snapshot.mergeCandidates(ofExercise: exerciseId)
    }

    private var selected: [Variant] {
        candidates.filter { selectedIds.contains($0.id) }
    }

    private var kept: Variant? {
        selected.first { $0.id == chosenKeptId }
            ?? store.snapshot.lastTrained(of: selected)
    }

    var body: some View {
        let candidates = candidates
        let selected = selected
        let kept = kept
        let preview = kept.flatMap { variant in
            store.snapshot.mergingVariants(selectedIds, into: variant.id)?.variants
                .first { $0.id == variant.id }
        }
        NavigationStack {
            Form {
                Section {
                    ForEach(candidates) { variant in
                        row(variant, isEnabled: canSelect(variant))
                    }
                } header: {
                    Text(String(appLocalized: "Which ones are the same machine?"))
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Only combine machines that are really the same, because their weights are compared afterwards."
                        )
                    )
                }

                Section(String(appLocalized: "Afterwards")) {
                    if let kept, let preview {
                        LabeledTextField(
                            title: String(appLocalized: "Name (optional)"),
                            placeholder: preview.name
                                ?? String(appLocalized: "e.g., brand or place"),
                            text: $name
                        )
                        Picker(
                            String(appLocalized: "Weights and settings of"),
                            selection: Binding(get: { kept.id }, set: { chosenKeptId = $0 })
                        ) {
                            ForEach(selected) { variant in
                                Text(store.distinctName(of: variant, among: selected))
                                    .tag(variant.id)
                            }
                        }
                        LabeledContent(
                            String(appLocalized: "Gyms"),
                            value: store.availabilitySummary(of: preview)
                        )
                        LabeledContent(
                            String(appLocalized: "One history"),
                            value: workoutCount(selectedIds)
                        )
                    } else {
                        Text(
                            String(
                                appLocalized:
                                    "Select at least two machines with the same weight type."
                            )
                        )
                        .foregroundStyle(.secondaryText)
                    }
                }

                if isWorkoutRunning {
                    Section {
                        Label(
                            String(
                                appLocalized:
                                    "Finish or discard the running workout before you combine machines."
                            ),
                            systemImage: "info.circle"
                        )
                    }
                }

                Section {
                    Button {
                        showConfirmation = true
                    } label: {
                        Text(String(appLocalized: "Combine"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(preview == nil || isWorkoutRunning)
                    .confirmationDialog(
                        String(appLocalized: "Combine these machines?"),
                        isPresented: $showConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button(
                            String(appLocalized: "Combine \(selected.count) machines"),
                            role: .destructive
                        ) {
                            merge()
                        }
                        Button(String(appLocalized: "Cancel"), role: .cancel) {}
                    } message: {
                        Text(
                            String(
                                appLocalized:
                                    "All sets are kept. This cannot be undone. Create a backup in the settings first if you want to be able to go back."
                            )
                        )
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(String(appLocalized: "Combine machines"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // A symbol leaves room for the title.
                    Button(String(appLocalized: "Cancel"), systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
    }

    private func canSelect(_ variant: Variant) -> Bool {
        selected.allSatisfy { $0.weightKind == variant.weightKind }
    }

    private func workoutCount(_ ids: Set<UUID>) -> String {
        let count = store.snapshot.workoutCount(ofVariants: ids)
        return count == 1
            ? String(appLocalized: "1 workout") : String(appLocalized: "\(count) workouts")
    }

    private func merge() {
        guard let kept else { return }
        if store.mergeVariants(selectedIds, into: kept.id, name: name) { dismiss() }
    }

    private func row(_ variant: Variant, isEnabled: Bool) -> some View {
        let isSelected = selectedIds.contains(variant.id)
        return Button {
            if isSelected {
                selectedIds.remove(variant.id)
            } else {
                selectedIds.insert(variant.id)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppFormatting.variantDescription(variant))
                        .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                    Text(
                        [
                            store.availabilitySummary(of: variant),
                            AppFormatting.weightKindLabel(variant.weightKind),
                            workoutCount([variant.id]),
                        ].joined(separator: " · ")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(
                        isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondaryText)
                    )
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
