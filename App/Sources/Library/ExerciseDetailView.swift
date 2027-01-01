import GymCore
import SwiftUI

/// Displays the trained muscles, history, variants and instructions of one exercise.
struct ExerciseDetailView: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    @State private var showNewVariant = false
    @State private var showMerge = false
    @State private var variantToDelete: Variant?
    @State private var showEditExercise = false
    /// Variant whose instructions are shown. Nil or a deleted one stands for the first variant.
    @State private var instructionsVariantId: UUID?

    private var exercise: Exercise? {
        store.snapshot.exercises.first { $0.id == exerciseId }
    }

    private var variants: [Variant] {
        store.snapshot.variants.filter { $0.exerciseId == exerciseId }
    }

    private var mainImages: [MainImageBannerItem] {
        variants.compactMap { variant in
            store.mainImage(of: variant.id).map {
                MainImageBannerItem(
                    id: variant.id,
                    title:
                        "\(AppFormatting.variantName(variant)) · \(store.availabilitySummary(of: variant))",
                    mainImage: $0
                )
            }
        }
    }

    var body: some View {
        Group {
            if let exercise {
                List {
                    if !mainImages.isEmpty {
                        Section {
                            MainImageBanner(items: mainImages)
                                .listRowInsets(EdgeInsets())
                        }
                    }

                    if !exercise.primaryMuscles.isEmpty || !exercise.secondaryMuscles.isEmpty
                        || !exercise.description.isEmpty
                    {
                        Section(String(appLocalized: "Muscles")) {
                            if !exercise.primaryMuscles.isEmpty
                                || !exercise.secondaryMuscles.isEmpty
                            {
                                TrainedMusclesView(exercise: exercise)
                            }
                            if !exercise.description.isEmpty {
                                Text(exercise.description)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                    }

                    ExerciseHistorySection(exerciseId: exercise.id, variants: variants)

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
                                    HStack(spacing: 12) {
                                        if let mainImage = store.mainImage(of: variant.id) {
                                            MainImageThumbnail(mainImage: mainImage)
                                        }
                                        variantRow(variant)
                                    }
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
                                // On the row, because the dialog points at the view it is attached to.
                                .confirmationDialog(
                                    String(appLocalized: "Delete this variant?"),
                                    isPresented: Binding(
                                        get: { variantToDelete?.id == variant.id },
                                        set: { if !$0 { variantToDelete = nil } }
                                    ),
                                    titleVisibility: .visible
                                ) {
                                    Button(
                                        String(appLocalized: "Delete variant"),
                                        role: .destructive
                                    ) {
                                        store.deleteVariant(id: variant.id)
                                    }
                                    Button(String(appLocalized: "Cancel"), role: .cancel) {}
                                } message: {
                                    Text(
                                        String(
                                            appLocalized:
                                                "The variant will be permanently removed. Its logged sets stay in your history without the exercise name."
                                        )
                                    )
                                }
                                // In a row of its own, because the row above opens the editor.
                                let mediaFiles = store.mediaFiles(of: variant.id)
                                if !mediaFiles.isEmpty {
                                    VariantMediaStrip(files: mediaFiles)
                                        .listRowSeparator(.hidden, edges: .top)
                                }
                            }
                        }
                        Button {
                            showNewVariant = true
                        } label: {
                            Label(String(appLocalized: "Add variant"), systemImage: "plus.circle")
                        }
                        if store.snapshot.mergeCandidates(ofExercise: exercise.id).count > 1 {
                            Button {
                                showMerge = true
                            } label: {
                                Label(
                                    String(appLocalized: "Combine duplicate machines"),
                                    systemImage: "arrow.triangle.merge"
                                )
                            }
                        }
                    }

                    instructionsSection
                }
                .navigationTitle(exercise.name)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(appLocalized: "Edit")) {
                            showEditExercise = true
                        }
                    }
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
                .sheet(isPresented: $showMerge) {
                    MergeVariantsSheet(exerciseId: exercise.id)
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

    @ViewBuilder
    private var instructionsSection: some View {
        if let variant = variants.first(where: { $0.id == instructionsVariantId }) ?? variants.first
        {
            let instructions = store.instructions(for: variant)
            Section(String(appLocalized: "Instructions")) {
                if variants.count > 1 {
                    Picker(
                        String(appLocalized: "Variant"),
                        selection: Binding(
                            get: { variant.id },
                            set: { instructionsVariantId = $0 }
                        )
                    ) {
                        ForEach(variants) { option in
                            Text(store.distinctName(of: option, among: variants)).tag(option.id)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(instructionsOrigin(of: variant, hasInstructions: instructions != nil))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    if let instructions {
                        ExerciseInstructionsView(instructions: instructions)
                    }
                }
                NavigationLink {
                    VariantEditorView(exerciseId: exerciseId, existingVariant: variant)
                } label: {
                    Text(String(appLocalized: "Change instructions for this variant"))
                        .foregroundStyle(.tint)
                }
            }
        }
    }

    private func instructionsOrigin(of variant: Variant, hasInstructions: Bool) -> String {
        guard hasInstructions else {
            return String(appLocalized: "No instructions for this variant yet.")
        }
        return variant.setup != nil || variant.execution != nil
            ? String(appLocalized: "Your own instructions")
            : String(appLocalized: "Default instructions")
    }

    private func variantRow(_ variant: Variant) -> some View {
        let unit = store.weightUnit(for: variant)
        return VStack(alignment: .leading, spacing: 4) {
            Text(AppFormatting.variantName(variant))
                .font(.body.weight(.medium))
            HStack(spacing: 8) {
                if variant.name != nil {
                    Text(AppFormatting.localizedEquipment(variant.equipment))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Text(AppFormatting.weightKindLabel(variant.weightKind))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(store.availabilitySummary(of: variant))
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
}
