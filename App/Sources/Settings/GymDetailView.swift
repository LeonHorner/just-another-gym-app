import GymCore
import SwiftUI

/// Detail screen for a single gym: rename, toggle default gym, inspect/assign/unassign
/// gym-specific machines, view universal all-gym variants, and delete the gym safely.
struct GymDetailView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let gymId: UUID

    @State private var editedName = ""
    @State private var didLoad = false
    @State private var showAssignSheet = false
    @State private var confirmDelete = false

    private var gym: Gym? {
        store.snapshot.gyms.first { $0.id == gymId }
    }

    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: gymId)
    }

    private var assignedVariants: [Variant] {
        store.snapshot.variants
            .filter { $0.gymAvailability == .selectedGyms && $0.gymIds.contains(gymId) }
            .sorted { exerciseName(for: $0.exerciseId).localizedCaseInsensitiveCompare(exerciseName(for: $1.exerciseId)) == .orderedAscending }
    }

    private var assignableVariants: [Variant] {
        store.snapshot.variants
            .filter { $0.gymAvailability == .selectedGyms && !$0.gymIds.contains(gymId) }
            .sorted { exerciseName(for: $0.exerciseId).localizedCaseInsensitiveCompare(exerciseName(for: $1.exerciseId)) == .orderedAscending }
    }

    private var allGymsVariants: [Variant] {
        store.snapshot.variants
            .filter { $0.gymAvailability == .allGyms }
            .sorted { exerciseName(for: $0.exerciseId).localizedCaseInsensitiveCompare(exerciseName(for: $1.exerciseId)) == .orderedAscending }
    }

    var body: some View {
        Group {
            if let gym {
                List {
                    detailsSection(gym: gym)
                    weightUnitSection(gym: gym)
                    assignedMachinesSection(gym: gym)
                    allGymsSection
                    deleteSection
                }
                .dismissibleKeyboard()
                .navigationTitle(gym.name)
                .onAppear {
                    guard !didLoad else { return }
                    editedName = gym.name
                    didLoad = true
                }
                .sheet(isPresented: $showAssignSheet) {
                    assignVariantSheet(gym: gym)
                }
                .confirmationDialog(
                    String(localized: "Delete this gym?"),
                    isPresented: $confirmDelete,
                    titleVisibility: .visible
                ) {
                    Button(String(localized: "Delete"), role: .destructive) {
                        store.deleteGym(id: gym.id)
                        dismiss()
                    }
                    Button(String(localized: "Cancel"), role: .cancel) {}
                } message: {
                    Text(String(localized: "Your workouts and exercise history stay intact. Gym-specific variants will only be unassigned from this gym."))
                }
            } else {
                ContentUnavailableView(
                    String(localized: "Gym not found"),
                    systemImage: "building.2"
                )
            }
        }
    }

    private func detailsSection(gym: Gym) -> some View {
        let trimmed = editedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return Section(String(localized: "Gym details")) {
            LabeledTextField(
                title: String(localized: "Gym name"),
                placeholder: String(localized: "Gym name"),
                text: $editedName
            )

            if !trimmed.isEmpty && trimmed != gym.name {
                Button(String(localized: "Save name")) {
                    store.renameGym(id: gym.id, to: trimmed)
                }
                .fontWeight(.semibold)
            }

            Toggle(
                String(localized: "Use as default gym"),
                isOn: Binding(
                    get: { store.lastSelectedGymId == gym.id },
                    set: { isDefault in
                        store.setLastSelectedGym(isDefault ? gym.id : nil)
                    }
                )
            )
        }
    }

    private func weightUnitSection(gym: Gym) -> some View {
        Section {
            Picker(
                String(localized: "Weight unit"),
                selection: Binding(
                    get: { gym.weightUnit },
                    set: { store.setWeightUnit($0, ofGym: gym.id) }
                )
            ) {
                Text(String(localized: "Default (\(store.weightUnit.rawValue))")).tag(WeightUnit?.none)
                ForEach(WeightUnit.allCases, id: \.self) { unit in
                    Text(unit.rawValue).tag(Optional(unit))
                }
            }
        } footer: {
            Text(String(localized: "Weights in this gym are shown and entered in this unit. Switching converts them; what you logged stays the same."))
        }
    }

    private func assignedMachinesSection(gym: Gym) -> some View {
        Section(String(localized: "Assigned machines")) {
            if assignedVariants.isEmpty {
                Text(String(localized: "No gym-specific machines assigned yet. You can assign them here or directly inside your workout."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(assignedVariants) { variant in
                    NavigationLink {
                        VariantEditorView(
                            exerciseId: variant.exerciseId,
                            existingVariant: variant,
                            weightUnit: weightUnit
                        )
                    } label: {
                        variantRow(variant)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.removeVariant(variant.id, fromGym: gym.id)
                        } label: {
                            Label(String(localized: "Remove from gym"), systemImage: "minus.circle")
                        }
                    }
                }
            }

            Button {
                showAssignSheet = true
            } label: {
                Label(String(localized: "Assign existing variant"), systemImage: "plus.circle")
            }
        }
    }

    private var allGymsSection: some View {
        Section {
            if allGymsVariants.isEmpty {
                Text(String(localized: "No universal variants yet."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(allGymsVariants) { variant in
                    NavigationLink {
                        VariantEditorView(
                            exerciseId: variant.exerciseId,
                            existingVariant: variant,
                            weightUnit: weightUnit
                        )
                    } label: {
                        variantRow(variant)
                    }
                }
            }
        } header: {
            Text(String(localized: "All-gym variants"))
        } footer: {
            Text(String(localized: "Available automatically in every gym."))
        }
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label(String(localized: "Delete gym"), systemImage: "trash")
            }
        }
    }

    private func assignVariantSheet(gym: Gym) -> some View {
        NavigationStack {
            List {
                if assignableVariants.isEmpty {
                    ContentUnavailableView(
                        String(localized: "No unassigned variants"),
                        systemImage: "dumbbell",
                        description: Text(String(localized: "All gym-specific variants are already assigned to this gym."))
                    )
                } else {
                    ForEach(assignableVariants) { variant in
                        Button {
                            store.adoptVariant(variant.id, forGym: gym.id)
                            showAssignSheet = false
                        } label: {
                            HStack {
                                variantRow(variant)
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(String(localized: "Assign existing variant"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) {
                        showAssignSheet = false
                    }
                }
            }
        }
    }

    private func variantRow(_ variant: Variant) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(exerciseName(for: variant.exerciseId))
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
            HStack(spacing: 6) {
                Text(AppFormatting.localizedEquipment(variant.equipment))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let base = variant.baseWeight {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text(String(localized: "Base weight: \(AppFormatting.formatWeightNumber(base, unit: weightUnit)) \(weightUnit.rawValue)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !variant.settings.isEmpty {
                Label(variant.settings, systemImage: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private func exerciseName(for exerciseId: UUID) -> String {
        store.snapshot.exercises.first(where: { $0.id == exerciseId })?.name ?? String(localized: "Exercise")
    }
}

#Preview {
    let store = GymStore.makePreviewStore(populated: true)
    NavigationStack {
        if let firstGym = store.snapshot.gyms.first {
            GymDetailView(gymId: firstGym.id)
        }
    }
    .environment(store)
}
