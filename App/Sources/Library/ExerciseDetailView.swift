import GymCore
import SwiftUI

/// Displays muscle groups, description, and gym/equipment variants for one exercise.
struct ExerciseDetailView: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    @State private var showNewVariant = false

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
                                value: exercise.primaryMuscles.joined(separator: ", ")
                            )
                        }
                        if !exercise.secondaryMuscles.isEmpty {
                            LabeledContent(
                                String(localized: "Secondary muscles"),
                                value: exercise.secondaryMuscles.joined(separator: ", ")
                            )
                        }
                        if !exercise.description.isEmpty {
                            Text(exercise.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section(String(localized: "Equipment variants")) {
                        if variants.isEmpty {
                            Text(String(localized: "No equipment variants yet. Add one to log sets and track progress."))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(variants) { variant in
                                NavigationLink {
                                    VariantEditorView(exerciseId: exercise.id, existingVariant: variant)
                                } label: {
                                    variantRow(variant)
                                }
                            }
                            .onDelete { offsets in
                                for index in offsets {
                                    store.deleteVariant(id: variants[index].id)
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
                .sheet(isPresented: $showNewVariant) {
                    NavigationStack {
                        VariantEditorView(exerciseId: exercise.id, existingVariant: nil, isPresentedModally: true)
                    }
                }
            } else {
                ContentUnavailableView(
                    String(localized: "Exercise not found"),
                    systemImage: "questionmark.circle"
                )
            }
        }
    }

    private func variantRow(_ variant: Variant) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(variant.equipment)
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
