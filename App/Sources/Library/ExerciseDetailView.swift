import GymCore
import SwiftUI

/// Displays muscle groups, description, and gym/equipment variants for one exercise.
struct ExerciseDetailView: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    @State private var showNewVariant = false
    @State private var variantToDelete: Variant?
    @State private var showEditExercise = false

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
                    Section(String(appLocalized: "Overview")) {
                        if !exercise.primaryMuscles.isEmpty {
                            LabeledContent(
                                String(appLocalized: "Primary muscles"),
                                value: AppFormatting.localizedMusclesJoined(exercise.primaryMuscles)
                            )
                        }
                        if !exercise.secondaryMuscles.isEmpty {
                            LabeledContent(
                                String(appLocalized: "Secondary muscles"),
                                value: AppFormatting.localizedMusclesJoined(
                                    exercise.secondaryMuscles
                                )
                            )
                        }
                        if !exercise.description.isEmpty {
                            Text(exercise.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    }

                    Section(String(appLocalized: "Exercise variants")) {
                        if variants.isEmpty {
                            Text(
                                String(
                                    appLocalized:
                                        "No exercise variants yet. Add one to log sets and track progress."
                                )
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                        } else {
                            ForEach(variants) { variant in
                                NavigationLink {
                                    VariantEditorView(
                                        exerciseId: exercise.id,
                                        existingVariant: variant
                                    )
                                } label: {
                                    variantRow(variant)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    // Without the destructive role the row stays in place until the deletion is confirmed.
                                    Button {
                                        variantToDelete = variant
                                    } label: {
                                        Label(String(appLocalized: "Delete"), systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                                if let instructions = store.instructions(for: variant) {
                                    DisclosureGroup {
                                        ExerciseInstructionsView(instructions: instructions)
                                    } label: {
                                        Text(String(appLocalized: "Instructions"))
                                            .accessibilityLabel(
                                                "\(String(appLocalized: "Instructions")), \(AppFormatting.localizedEquipment(variant.equipment))"
                                            )
                                    }
                                }
                            }
                        }
                        Button {
                            showNewVariant = true
                        } label: {
                            Label(String(appLocalized: "Add variant"), systemImage: "plus.circle")
                        }
                    }
                }
                .navigationTitle(exercise.name)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(appLocalized: "Edit")) {
                            showEditExercise = true
                        }
                    }
                }
                .confirmationDialog(
                    String(appLocalized: "Delete this variant?"),
                    isPresented: Binding(
                        get: { variantToDelete != nil },
                        set: { if !$0 { variantToDelete = nil } }
                    ),
                    titleVisibility: .visible,
                    presenting: variantToDelete
                ) { target in
                    Button(String(appLocalized: "Delete variant"), role: .destructive) {
                        store.deleteVariant(id: target.id)
                    }
                    Button(String(appLocalized: "Cancel"), role: .cancel) {}
                } message: { _ in
                    Text(
                        String(
                            appLocalized:
                                "The variant will be permanently removed. Its logged sets stay in your history without the exercise name."
                        )
                    )
                }
                .sheet(isPresented: $showNewVariant) {
                    NavigationStack {
                        VariantEditorView(
                            exerciseId: exercise.id,
                            existingVariant: nil,
                            isPresentedModally: true
                        )
                    }
                }
                .sheet(isPresented: $showEditExercise) {
                    ExerciseFormView(exercise: exercise)
                }
            } else {
                ContentUnavailableView(
                    String(appLocalized: "Exercise not found"),
                    systemImage: "questionmark.circle"
                )
            }
        }
    }

    private func variantRow(_ variant: Variant) -> some View {
        let unit = store.weightUnit(for: variant)
        return VStack(alignment: .leading, spacing: 4) {
            Text(AppFormatting.localizedEquipment(variant.equipment))
                .font(.body.weight(.medium))
            HStack(spacing: 8) {
                Text(AppFormatting.weightKindLabel(variant.weightKind))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(availabilitySummary(variant))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            if let base = variant.baseWeight {
                Label(
                    String(
                        appLocalized:
                            "Base weight: \(AppFormatting.formatWeightNumber(base, unit: unit)) \(unit.rawValue)"
                    ),
                    systemImage: "scalemass"
                )
                .font(.caption)
                .foregroundStyle(.secondaryText)
            }
            if !variant.settings.isEmpty {
                Label(variant.settings, systemImage: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .padding(.vertical, 2)
    }

    private func availabilitySummary(_ variant: Variant) -> String {
        if variant.gymAvailability == .allGyms {
            return String(appLocalized: "All gyms")
        }
        let names = store.snapshot.gyms
            .filter { variant.gymIds.contains($0.id) }
            .map(\.name)
        if names.isEmpty {
            return String(appLocalized: "No gym assigned")
        }
        return names.joined(separator: ", ")
    }
}
