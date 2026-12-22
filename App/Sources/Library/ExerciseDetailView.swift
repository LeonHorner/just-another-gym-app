import GymCore
import SwiftUI

/// Displays muscle groups, description, and gym/equipment variants for one exercise.
struct ExerciseDetailView: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    @State private var showNewVariant = false
    @State private var variantToDelete: Variant?
    @State private var showEditExercise = false
    @State private var editName = ""
    @State private var editPrimary = ""
    @State private var editSecondary = ""
    @State private var editDescription = ""

    private var exercise: Exercise? {
        store.snapshot.exercises.first { $0.id == exerciseId }
    }

    private var variants: [Variant] {
        store.snapshot.variants.filter { $0.exerciseId == exerciseId }
    }

    var body: some View {
        Group {
            if let exercise {
                List {
                    Section(String(localized: "Overview")) {
                        if !exercise.primaryMuscles.isEmpty {
                            LabeledContent(
                                String(localized: "Primary muscles"),
                                value: AppFormatting.localizedMusclesJoined(exercise.primaryMuscles)
                            )
                        }
                        if !exercise.secondaryMuscles.isEmpty {
                            LabeledContent(
                                String(localized: "Secondary muscles"),
                                value: AppFormatting.localizedMusclesJoined(exercise.secondaryMuscles)
                            )
                        }
                        if !exercise.description.isEmpty {
                            Text(exercise.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section(String(localized: "Exercise variants")) {
                        if variants.isEmpty {
                            Text(String(localized: "No exercise variants yet. Add one to log sets and track progress."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(variants) { variant in
                                NavigationLink {
                                    VariantEditorView(exerciseId: exercise.id, existingVariant: variant)
                                } label: {
                                    variantRow(variant)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    // Without the destructive role the row stays in place until the deletion is confirmed.
                                    Button {
                                        variantToDelete = variant
                                    } label: {
                                        Label(String(localized: "Delete"), systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                                if let instructions = store.instructions(for: variant) {
                                    DisclosureGroup {
                                        ExerciseInstructionsView(instructions: instructions)
                                    } label: {
                                        Text(String(localized: "Instructions"))
                                            .accessibilityLabel(
                                                "\(String(localized: "Instructions")), \(AppFormatting.localizedEquipment(variant.equipment))"
                                            )
                                    }
                                }
                            }
                        }
                        Button {
                            showNewVariant = true
                        } label: {
                            Label(String(localized: "Add variant"), systemImage: "plus.circle")
                        }
                    }
                }
                .navigationTitle(exercise.name)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "Edit")) {
                            editName = exercise.name
                            editPrimary = exercise.primaryMuscles.joined(separator: ", ")
                            editSecondary = exercise.secondaryMuscles.joined(separator: ", ")
                            editDescription = exercise.description
                            showEditExercise = true
                        }
                    }
                }
                .confirmationDialog(
                    String(localized: "Delete this variant?"),
                    isPresented: Binding(
                        get: { variantToDelete != nil },
                        set: { if !$0 { variantToDelete = nil } }
                    ),
                    titleVisibility: .visible,
                    presenting: variantToDelete
                ) { target in
                    Button(String(localized: "Delete variant"), role: .destructive) {
                        store.deleteVariant(id: target.id)
                    }
                    Button(String(localized: "Cancel"), role: .cancel) {}
                } message: { _ in
                    Text(String(localized: "The variant will be permanently removed. Its logged sets stay in your history without the exercise name."))
                }
                .sheet(isPresented: $showNewVariant) {
                    NavigationStack {
                        VariantEditorView(exerciseId: exercise.id, existingVariant: nil, isPresentedModally: true)
                    }
                }
                .sheet(isPresented: $showEditExercise) {
                    editExerciseSheet(exercise: exercise)
                }
            } else {
                ContentUnavailableView(
                    String(localized: "Exercise not found"),
                    systemImage: "questionmark.circle"
                )
            }
        }
    }

    private func editExerciseSheet(exercise: Exercise) -> some View {
        NavigationStack {
            Form {
                Section(String(localized: "Details")) {
                    LabeledTextField(
                        title: String(localized: "Exercise name"),
                        placeholder: String(localized: "e.g., Incline Chest Press"),
                        text: $editName
                    )
                    LabeledTextField(
                        title: String(localized: "Primary muscles"),
                        placeholder: String(localized: "Comma separated"),
                        text: $editPrimary
                    )
                    LabeledTextField(
                        title: String(localized: "Secondary muscles (optional)"),
                        placeholder: String(localized: "Comma separated"),
                        text: $editSecondary
                    )
                }
                Section(String(localized: "Description")) {
                    LabeledTextField(
                        title: String(localized: "Description / cues"),
                        placeholder: String(localized: "Notes or cues"),
                        text: $editDescription,
                        axis: .vertical,
                        lineLimit: 3...6
                    )
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(String(localized: "Edit exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { showEditExercise = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save")) {
                        let primary = editPrimary
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let secondary = editSecondary
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let updated = Exercise(
                            id: exercise.id,
                            name: editName.trimmingCharacters(in: .whitespacesAndNewlines),
                            primaryMuscles: primary,
                            secondaryMuscles: secondary,
                            description: editDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        store.saveExercise(updated)
                        showEditExercise = false
                    }
                    .disabled(editName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func variantRow(_ variant: Variant) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(AppFormatting.localizedEquipment(variant.equipment))
                .font(.body.weight(.medium))
            HStack(spacing: 8) {
                Text(AppFormatting.weightKindLabel(variant.weightKind))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(availabilitySummary(variant))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let base = variant.baseWeight {
                Label(
                    String(localized: "Base weight: \(AppFormatting.formatNumber(base)) \(store.weightUnit.rawValue)"),
                    systemImage: "scalemass"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if !variant.settings.isEmpty {
                Label(variant.settings, systemImage: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func availabilitySummary(_ variant: Variant) -> String {
        if variant.gymAvailability == .allGyms {
            return String(localized: "All gyms")
        }
        let names = store.snapshot.gyms
            .filter { variant.gymIds.contains($0.id) }
            .map(\.name)
        if names.isEmpty {
            return String(localized: "No gym assigned")
        }
        return names.joined(separator: ", ")
    }
}
