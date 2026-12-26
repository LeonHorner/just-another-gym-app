import GymCore
import SwiftUI
import UIKit

/// In-workout exercise details sheet opened by tapping an exercise header card.
/// Shows the active variant configuration, machine settings, local media/links,
/// variant switching/editing, exercise description, session note, and recent history.
struct ActiveExerciseDetailSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: ActiveWorkoutViewModel
    let exerciseIndex: Int

    @State private var showCreateVariant = false
    /// Applied once the editor is gone, because an alert cannot appear while a sheet is closing.
    @State private var createdVariant: Variant?
    /// Applied once the list of other gyms is closed, so that the question about logged sets can appear.
    @State private var otherGymVariant: Variant?
    /// Waits for the decision about the sets already logged.
    @State private var pendingVariant: Variant?

    private var item: ActiveExerciseItem? {
        guard viewModel.exercises.indices.contains(exerciseIndex) else { return nil }
        return viewModel.exercises[exerciseIndex]
    }

    private var exercise: Exercise? {
        guard let item else { return nil }
        return store.snapshot.exercises.first { $0.id == item.exerciseId }
    }

    private var activeVariant: Variant? {
        guard let vid = item?.variantId else { return nil }
        return store.snapshot.variants.first { $0.id == vid }
    }

    private var recentSessions: [(session: WorkoutSession, sets: [WorkoutSet])] {
        guard let variant = activeVariant else { return [] }
        return store.snapshot.sessions
            .sorted { $0.startedAt > $1.startedAt }
            .compactMap { session in
                let working = session.exercises
                    .filter { $0.variantId == variant.id }
                    .flatMap(\.sets)
                    .filter { $0.type == .working }
                return working.isEmpty ? nil : (session, working)
            }
            .prefix(3)
            .map { $0 }
    }

    /// Unit of the gym of this workout.
    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: viewModel.gymId)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let item, let exercise {
                    Form {
                        if let variant = activeVariant {
                            activeVariantSection(variant: variant)
                            if let instructions = store.instructions(for: variant) {
                                Section(String(appLocalized: "Instructions")) {
                                    ExerciseInstructionsView(instructions: instructions)
                                }
                            }
                        }

                        targetSection(item: item)
                        switchVariantSection(item: item, exercise: exercise)
                        exerciseInfoSection(exercise: exercise)
                        sessionNoteSection(exerciseIndex: exerciseIndex)

                        if activeVariant != nil {
                            recentHistorySection(kind: activeVariant?.weightKind ?? .absolute)
                        }
                    }
                    .dismissibleKeyboard()
                    .navigationTitle(exercise.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .alert(
                        String(appLocalized: "Switch the logged sets too?"),
                        isPresented: Binding(
                            get: { pendingVariant != nil },
                            set: { if !$0 { pendingVariant = nil } }
                        ),
                        presenting: pendingVariant
                    ) { variant in
                        Button(String(appLocalized: "Only the next sets")) {
                            useVariant(variant, includesLoggedSets: false)
                        }
                        Button(String(appLocalized: "Logged sets too")) {
                            useVariant(variant, includesLoggedSets: true)
                        }
                        Button(String(appLocalized: "Cancel"), role: .cancel) {}
                    } message: { _ in
                        let equipment =
                            activeVariant.map { AppFormatting.localizedEquipment($0.equipment) }
                            ?? ""
                        Text(
                            String(
                                appLocalized: "The sets you logged so far belong to “\(equipment)”."
                            )
                        )
                    }
                    .sheet(
                        isPresented: $showCreateVariant,
                        onDismiss: {
                            createdVariant.map(switchVariant(to:))
                            createdVariant = nil
                        }
                    ) {
                        NavigationStack {
                            VariantEditorView(
                                exerciseId: exercise.id,
                                existingVariant: nil,
                                isPresentedModally: true,
                                weightUnit: weightUnit
                            ) { saved in
                                if let gymId = viewModel.gymId {
                                    store.adoptVariant(saved.id, forGym: gymId)
                                }
                                createdVariant = saved
                            }
                        }
                    }
                } else {
                    ContentUnavailableView(
                        String(appLocalized: "Exercise not found"),
                        systemImage: "questionmark.circle"
                    )
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    /// Target repetitions and rest of the running workout. The plan stays as it is.
    private func targetSection(item: ActiveExerciseItem) -> some View {
        let range = item.repRange
        return Section {
            Stepper(
                String(appLocalized: "Min reps: \(range.min)"),
                value: Binding(
                    get: { range.min },
                    set: {
                        updateTarget(
                            RepRange(min: $0, max: max($0, range.max)),
                            rest: item.restSeconds
                        )
                    }
                ),
                in: 1...50
            )
            Stepper(
                String(appLocalized: "Max reps: \(range.max)"),
                value: Binding(
                    get: { range.max },
                    set: {
                        updateTarget(
                            RepRange(min: min($0, range.min), max: $0),
                            rest: item.restSeconds
                        )
                    }
                ),
                in: 1...50
            )
            Stepper(
                String(appLocalized: "Rest: \(item.restSeconds) s"),
                value: Binding(get: { item.restSeconds }, set: { updateTarget(range, rest: $0) }),
                in: 0...600,
                step: 15
            )
        } header: {
            Text(String(appLocalized: "Target for this workout"))
        } footer: {
            Text(String(appLocalized: "Your plan stays as it is."))
                .foregroundStyle(.secondaryText)
        }
    }

    private func updateTarget(_ range: RepRange, rest: Int) {
        viewModel.updateTarget(
            exerciseIndex: exerciseIndex,
            repRange: range,
            restSeconds: rest,
            store: store
        )
    }

    private func activeVariantSection(variant: Variant) -> some View {
        let localFiles = store.localMediaByVariant[variant.id]?.localFilenames ?? []
        return Section(String(appLocalized: "Active variant")) {
            LabeledContent(
                String(appLocalized: "Equipment"),
                value: AppFormatting.localizedEquipment(variant.equipment)
            )
            LabeledContent(
                String(appLocalized: "Weight type"),
                value: AppFormatting.weightKindLabel(variant.weightKind)
            )
            if let weights = variant.availableWeights {
                LabeledContent(
                    String(appLocalized: "Fixed weights"),
                    value:
                        "\(weights.map { AppFormatting.formatWeightNumber($0, unit: weightUnit) }.joined(separator: " · ")) \(weightUnit.rawValue)"
                )
            } else if let step = variant.weightStep {
                LabeledContent(
                    String(appLocalized: "Weight step"),
                    value:
                        "\(AppFormatting.formatNumber(weightUnit.step(fromKilograms: step))) \(weightUnit.rawValue)"
                )
            }
            if let base = variant.baseWeight {
                LabeledContent(
                    String(appLocalized: "Base weight"),
                    value:
                        "\(AppFormatting.formatWeightNumber(base, unit: weightUnit)) \(weightUnit.rawValue)"
                )
            }
            LabeledContent(
                String(appLocalized: "Gyms"),
                value: availabilitySummary(variant)
            )
            if !variant.settings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label(
                        String(appLocalized: "Machine settings"),
                        systemImage: "slider.horizontal.3"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
                    Text(variant.settings)
                        .font(.body)
                }
                .padding(.vertical, 2)
            }

            if !localFiles.isEmpty {
                mediaStrip(filenames: localFiles)
            }

            if let externalURL = variant.externalVideoURL {
                Link(destination: externalURL) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(appLocalized: "Open reference video"))
                            // Shows where the link leads before it is opened.
                            if let host = externalURL.host(percentEncoded: false) {
                                Text(verbatim: host)
                                    .font(.caption)
                            }
                        }
                    } icon: {
                        Image(systemName: "arrow.up.right.square")
                    }
                }
            }

            NavigationLink {
                VariantEditorView(
                    exerciseId: variant.exerciseId,
                    existingVariant: variant,
                    weightUnit: weightUnit
                ) { saved in
                    viewModel.refreshVariant(saved, forExerciseAt: exerciseIndex, store: store)
                }
            } label: {
                Label(String(appLocalized: "Edit variant"), systemImage: "pencil")
            }
        }
    }

    private func switchVariant(to variant: Variant) {
        if activeVariant != nil, viewModel.hasLoggedSets(exerciseIndex: exerciseIndex) {
            pendingVariant = variant
        } else {
            useVariant(variant, includesLoggedSets: true)
        }
    }

    private func useVariant(_ variant: Variant, includesLoggedSets: Bool) {
        viewModel.useVariant(
            variant,
            forExerciseAt: exerciseIndex,
            includesLoggedSets: includesLoggedSets,
            store: store
        )
    }

    private func mediaStrip(filenames: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(filenames, id: \.self) { filename in
                    if let url = LocalMediaStorage.url(for: filename),
                        let image = UIImage(contentsOfFile: url.path)
                    {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        Label(filename, systemImage: "film")
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(.tertiarySystemFill))
                            )
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func switchVariantSection(item: ActiveExerciseItem, exercise: Exercise) -> some View {
        let gymVariants = viewModel.variantsInGym(forExerciseAt: exerciseIndex, store: store)
        let otherGymVariants = viewModel.variantsFromOtherGyms(
            forExerciseAt: exerciseIndex,
            store: store
        )
        return Section(String(appLocalized: "Switch variant")) {
            ForEach(gymVariants) { variant in
                Button {
                    switchVariant(to: variant)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppFormatting.localizedEquipment(variant.equipment))
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(
                                "\(AppFormatting.weightKindLabel(variant.weightKind)) · \(availabilitySummary(variant))"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    .frame(minHeight: 44)
                }
            }

            if !otherGymVariants.isEmpty {
                NavigationLink {
                    otherGymsList(otherGymVariants)
                } label: {
                    LabeledContent(
                        String(appLocalized: "From other gyms"),
                        value: "\(otherGymVariants.count)"
                    )
                }
            }

            Button {
                showCreateVariant = true
            } label: {
                Label(String(appLocalized: "Create new variant"), systemImage: "plus.circle")
            }
        }
    }

    /// Names the gyms first, because the equipment is often the same everywhere.
    private func otherGymsList(_ variants: [Variant]) -> some View {
        let gymName = store.snapshot.gyms.first { $0.id == viewModel.gymId }?.name ?? ""
        return OtherGymVariantsList(
            variants: variants,
            gymName: gymName,
            availabilitySummary: availabilitySummary
        ) {
            otherGymVariant = $0
        }
        .onDisappear {
            otherGymVariant.map(switchVariant(to:))
            otherGymVariant = nil
        }
    }

    private func exerciseInfoSection(exercise: Exercise) -> some View {
        Section(String(appLocalized: "Exercise details")) {
            if !exercise.primaryMuscles.isEmpty {
                LabeledContent(
                    String(appLocalized: "Primary muscles"),
                    value: AppFormatting.localizedMusclesJoined(exercise.primaryMuscles)
                )
            }
            if !exercise.secondaryMuscles.isEmpty {
                LabeledContent(
                    String(appLocalized: "Secondary muscles"),
                    value: AppFormatting.localizedMusclesJoined(exercise.secondaryMuscles)
                )
            }
            if !exercise.description.isEmpty {
                Text(exercise.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
            if exercise.primaryMuscles.isEmpty && exercise.secondaryMuscles.isEmpty
                && exercise.description.isEmpty
            {
                Text(String(appLocalized: "No extra notes recorded for this exercise."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
        }
    }

    private func sessionNoteSection(exerciseIndex: Int) -> some View {
        Section(String(appLocalized: "Today's session")) {
            LabeledTextField(
                title: String(appLocalized: "Session note"),
                placeholder: String(appLocalized: "Optional note for today's workout"),
                text: Binding(
                    get: {
                        guard viewModel.exercises.indices.contains(exerciseIndex) else { return "" }
                        return viewModel.exercises[exerciseIndex].note ?? ""
                    },
                    set: { newValue in
                        guard viewModel.exercises.indices.contains(exerciseIndex) else { return }
                        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                        viewModel.exercises[exerciseIndex].note = trimmed.isEmpty ? nil : newValue
                    }
                ),
                axis: .vertical,
                lineLimit: 2...5
            )
        }
    }

    private func recentHistorySection(kind: WeightKind) -> some View {
        Section(String(appLocalized: "Recent history")) {
            if recentSessions.isEmpty {
                Text(String(appLocalized: "No previous sessions logged for this variant yet."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            } else {
                ForEach(Array(recentSessions.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(recentSessionTitle(entry.session))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondaryText)
                        Text(
                            entry.sets
                                .map {
                                    AppFormatting.formatSetCompact($0, unit: weightUnit, kind: kind)
                                }
                                .joined(separator: "  ·  ")
                        )
                        .font(.subheadline.monospacedDigit())
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    /// Training day and date, because the exercises done before explain different values.
    private func recentSessionTitle(_ session: WorkoutSession) -> String {
        let date = AppFormatting.formatDate(session.startedAt, date: .abbreviated, time: .omitted)
        return "\(store.workoutTitle(for: session)) · \(date)"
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

/// Variants of an exercise that the gym of the workout does not have yet.
private struct OtherGymVariantsList: View {
    @Environment(\.dismiss) private var dismiss

    let variants: [Variant]
    let gymName: String
    let availabilitySummary: (Variant) -> String
    let onChoose: (Variant) -> Void

    var body: some View {
        Form {
            Section {
                ForEach(variants) { variant in
                    Button {
                        onChoose(variant)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(availabilitySummary(variant))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(
                                    "\(AppFormatting.localizedEquipment(variant.equipment)) · \(AppFormatting.weightKindLabel(variant.weightKind))"
                                )
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                    }
                }
            } footer: {
                Text(
                    String(
                        appLocalized:
                            "Once you finish a workout with it, the variant is also assigned to “\(gymName)”. All its gyms share one history."
                    )
                )
                .foregroundStyle(.secondaryText)
            }
        }
        .navigationTitle(String(appLocalized: "From other gyms"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
