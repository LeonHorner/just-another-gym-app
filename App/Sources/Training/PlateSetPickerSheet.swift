import GymCore
import SwiftUI

/// Chooses, creates or edits the plate set that a variant uses in the gym of the workout.
struct PlateSetPickerSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let gymId: UUID
    let variantId: UUID

    @State private var editedPlateSet: PlateSet?
    @State private var showNewPlateSet = false

    private var gym: Gym? {
        store.snapshot.gyms.first { $0.id == gymId }
    }

    private var unit: WeightUnit {
        store.weightUnit(forGym: gymId)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let gym {
                    list(gym)
                        .navigationDestination(item: $editedPlateSet) { plateSet in
                            PlateSetEditorView(gym: gym, plateSet: plateSet, unit: unit)
                        }
                        .navigationDestination(isPresented: $showNewPlateSet) {
                            PlateSetEditorView(gym: gym, plateSet: nil, unit: unit) { saved in
                                store.updatePlates(ofGym: gymId) {
                                    $0.assignPlateSet(saved.id, toVariant: variantId)
                                }
                            }
                        }
                } else {
                    ContentUnavailableView(
                        String(appLocalized: "Gym not found"),
                        systemImage: "building.2"
                    )
                }
            }
            .navigationTitle(String(appLocalized: "Plate set"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        // The default of the smaller size is see-through and hard to read over the screen behind it.
        .presentationBackground(Color(.systemGroupedBackground))
    }

    private func list(_ gym: Gym) -> some View {
        let assigned = gym.assignedPlateSet(forVariant: variantId)
        return List {
            Section {
                if let defaultPlateSet = gym.defaultPlateSet {
                    row(
                        title: String(appLocalized: "Default of the gym"),
                        subtitle: defaultPlateSet.name,
                        isSelected: assigned == nil
                    ) {
                        assign(nil)
                    }
                }
                ForEach(gym.plateSets) { plateSet in
                    HStack {
                        row(
                            title: plateSet.name,
                            subtitle: AppFormatting.formatPlateSummary(plateSet, unit: unit),
                            isSelected: assigned?.id == plateSet.id
                        ) {
                            assign(plateSet.id)
                        }
                        Button {
                            editedPlateSet = plateSet
                        } label: {
                            Image(systemName: "pencil")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(String(appLocalized: "Edit \(plateSet.name)"))
                    }
                }
                Button {
                    showNewPlateSet = true
                } label: {
                    Label(String(appLocalized: "New plate set"), systemImage: "plus.circle")
                        .frame(minHeight: 44)
                }
            } header: {
                Text(gym.name)
            } footer: {
                Text(
                    String(
                        appLocalized:
                            "Applies to this exercise variant in this gym, also in later workouts."
                    )
                )
            }
        }
    }

    private func row(
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func assign(_ plateSetId: UUID?) {
        store.updatePlates(ofGym: gymId) { $0.assignPlateSet(plateSetId, toVariant: variantId) }
        dismiss()
    }
}
