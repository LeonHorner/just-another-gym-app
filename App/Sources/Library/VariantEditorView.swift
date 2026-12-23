import GymCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Editor for a single exercise variant, including weight configuration, machine settings,
/// multi-gym availability (`All gyms` vs. `Selected gyms`), local photo/video attachment, and external link.
struct VariantEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let exerciseId: UUID
    let existingVariant: Variant?
    var isPresentedModally: Bool = false
    /// Unit of the inputs, or nil for the unit of the gyms the variant belongs to.
    var weightUnit: WeightUnit?
    var onSaved: ((Variant) -> Void)?

    /// Fixed while the editor is open, because the entered numbers would otherwise change their meaning.
    @State private var unit: WeightUnit = .kg
    @State private var equipment = ""
    @State private var addedEquipmentTypes: [String] = []
    @State private var showNewEquipmentType = false
    @State private var newEquipmentType = ""
    @State private var weightKind: WeightKind = .absolute
    @State private var weightIncrement = WeightIncrementForm()
    @FocusState private var focusedWeightEntry: UUID?
    @State private var baseWeightText = ""
    @State private var settings = ""
    /// Own instruction texts; nil stands for the standard text, which is shown until it is changed.
    @State private var ownSetup: String?
    @State private var ownExecution: String?
    @State private var externalURLText = ""
    @State private var gymAvailability: GymAvailability = .selectedGyms
    @State private var selectedGymIds: Set<UUID> = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var attachments = AttachmentDraft()
    @State private var mediaError: String?
    /// The input when the editor opened, nil until it was loaded.
    @State private var originalInput: Input?

    private struct Input: Equatable {
        let equipment: String
        let weightKind: WeightKind
        let weightIncrement: WeightIncrementForm
        let baseWeightText: String
        let settings: String
        let ownSetup: String?
        let ownExecution: String?
        let externalURLText: String
        let gymAvailability: GymAvailability
        let selectedGymIds: Set<UUID>
        let attachments: AttachmentDraft
    }

    private var input: Input {
        Input(
            equipment: equipment,
            weightKind: weightKind,
            weightIncrement: weightIncrement,
            baseWeightText: baseWeightText,
            settings: settings,
            ownSetup: ownSetup,
            ownExecution: ownExecution,
            externalURLText: externalURLText,
            gymAvailability: gymAvailability,
            selectedGymIds: selectedGymIds,
            attachments: attachments
        )
    }

    private var hasChanges: Bool {
        originalInput.map { $0 != input } ?? false
    }

    var body: some View {
        Form {
            Section {
                equipmentPicker
                Button {
                    newEquipmentType = ""
                    showNewEquipmentType = true
                } label: {
                    Label(String(localized: "Add custom equipment type"), systemImage: "plus.circle")
                }
                Picker(String(localized: "Weight type"), selection: $weightKind) {
                    ForEach(WeightKind.allCases, id: \.self) { kind in
                        Text(AppFormatting.weightKindLabel(kind)).tag(kind)
                    }
                }
                if weightKind != .bodyweight {
                    LabeledTextField(
                        title: String(localized: "Base weight (\(unit.rawValue), optional)"),
                        placeholder: String(localized: "e.g., 35"),
                        text: $baseWeightText
                    )
                    .keyboardType(.decimalPad)
                }
            } header: {
                Text(String(localized: "Equipment"))
            } footer: {
                if weightKind != .bodyweight {
                    Text(baseWeightHelperText)
                }
            }

            if weightKind != .bodyweight {
                weightIncrementSection
            }

            Section {
                Picker(String(localized: "Gym availability"), selection: $gymAvailability) {
                    Text(String(localized: "All gyms")).tag(GymAvailability.allGyms)
                    Text(String(localized: "Selected gyms")).tag(GymAvailability.selectedGyms)
                }
                .pickerStyle(.segmented)

                if gymAvailability == .allGyms {
                    Text(String(localized: "Available automatically in every current and future gym with one shared history."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    if store.snapshot.gyms.isEmpty {
                        Text(String(localized: "No gyms added yet. You can leave this unassigned and assign it later."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.snapshot.gyms) { gym in
                            let isSelected = selectedGymIds.contains(gym.id)
                            Button {
                                if isSelected {
                                    selectedGymIds.remove(gym.id)
                                } else {
                                    selectedGymIds.insert(gym.id)
                                }
                            } label: {
                                HStack {
                                    Text(gym.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.tint)
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                        }
                        Text(
                            selectedGymIds.isEmpty
                                ? String(localized: "Without a gym this variant is not offered in workouts at a gym until you assign it.")
                                : String(localized: "Selected gyms share one history and weight progression for this machine.")
                        )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(String(localized: "Gyms"))
            }

            Section {
                LabeledTextField(
                    title: String(localized: "Machine settings"),
                    placeholder: String(localized: "Seat height, handle, pin, cue"),
                    text: $settings,
                    systemImage: "slider.horizontal.3",
                    axis: .vertical,
                    lineLimit: 2...5
                )
            } header: {
                Text(String(localized: "Machine settings"))
            }

            instructionsSection

            Section(String(localized: "Media & reference")) {
                PhotosPicker(
                    selection: $selectedPhotoItem,
                    matching: .any(of: [.images, .videos])
                ) {
                    Label(String(localized: "Add photo or short video"), systemImage: "photo.on.rectangle.angled")
                }

                ForEach(attachments.current, id: \.self) { filename in
                    HStack {
                        Label(filename, systemImage: "paperclip")
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Button(role: .destructive) {
                            attachments.remove(filename)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel(String(localized: "Delete attachment"))
                    }
                }

                LabeledTextField(
                    title: String(localized: "External video URL (optional)"),
                    placeholder: String(localized: "https://…"),
                    text: $externalURLText
                )
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if let mediaError {
                    Text(mediaError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .dismissibleKeyboard()
        .navigationTitle(existingVariant == nil ? String(localized: "New variant") : String(localized: "Edit variant"))
        .confirmsDiscardingChanges(hasChanges, showsBackButton: !isPresentedModally) {
            attachments.obsoleteAfterDiscarding.forEach(LocalMediaStorage.delete(filename:))
            dismiss()
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Save")) {
                    saveAndClose()
                }
                .disabled(equipment.isEmpty || (weightKind != .bodyweight && !weightIncrement.isValid))
            }
        }
        .alert(String(localized: "New equipment type"), isPresented: $showNewEquipmentType) {
            TextField(String(localized: "e.g., Landmine"), text: $newEquipmentType)
            Button(String(localized: "Cancel"), role: .cancel) {}
            Button(String(localized: "Add")) { addEquipmentType() }
                .disabled(newEquipmentType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(String(localized: "You can select it for other variants as well."))
        }
        .onChange(of: equipment) { oldValue, newValue in
            // Suggests the matching weight type for new variants only; existing history keeps its type.
            guard existingVariant == nil else { return }
            if newValue == EquipmentCatalog.bodyweight, weightKind == .absolute {
                weightKind = .bodyweight
            } else if oldValue == EquipmentCatalog.bodyweight, weightKind == .bodyweight {
                weightKind = .absolute
            }
        }
        .onAppear {
            guard originalInput == nil else { return }
            unit = weightUnit
                ?? existingVariant.map(store.weightUnit(for:))
                ?? store.weightUnit(forGym: store.lastSelectedGymId)
            if let existing = existingVariant {
                let shown = existing.expressed(in: unit)
                equipment = EquipmentCatalog.resolve(existing.equipment)
                weightKind = existing.weightKind
                weightIncrement = WeightIncrementForm(
                    weightStep: shown.weightStep,
                    availableWeights: shown.availableWeights
                )
                baseWeightText = shown.baseWeight.map { AppFormatting.formatNumber($0) } ?? ""
                settings = existing.settings
                ownSetup = existing.setup
                ownExecution = existing.execution
                externalURLText = existing.externalVideoURL?.absoluteString ?? ""
                gymAvailability = existing.gymAvailability
                selectedGymIds = Set(existing.gymIds)
                attachments = AttachmentDraft(saved: store.localMediaByVariant[existing.id]?.localFilenames ?? [])
            } else {
                weightIncrement = WeightIncrementForm(weightStep: unit.step(fromKilograms: 2.5))
                gymAvailability = .selectedGyms
                if let lastGym = store.lastSelectedGymId {
                    selectedGymIds = [lastGym]
                }
            }
            originalInput = input
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                await importSelectedMedia(item)
            }
        }
    }

    // MARK: - Equipment

    private var customEquipmentTypes: [String] {
        EquipmentCatalog.customTypes(used: store.snapshot.variants.map(\.equipment) + addedEquipmentTypes)
    }

    private var equipmentPicker: some View {
        Picker(String(localized: "Equipment"), selection: $equipment) {
            if equipment.isEmpty {
                Text(String(localized: "Select")).tag("")
            }
            ForEach(EquipmentCatalog.presets, id: \.self) { preset in
                Text(
                    preset == EquipmentCatalog.bodyweight
                        ? String(localized: "None / bodyweight")
                        : AppFormatting.localizedEquipment(preset)
                )
                .tag(preset)
            }
            if !customEquipmentTypes.isEmpty {
                Section(String(localized: "Custom types")) {
                    ForEach(customEquipmentTypes, id: \.self) { type in
                        Text(type).tag(type)
                    }
                }
            }
        }
    }

    private func addEquipmentType() {
        let type = EquipmentCatalog.resolve(newEquipmentType, existing: customEquipmentTypes)
        guard !type.isEmpty else { return }
        addedEquipmentTypes.append(type)
        equipment = type
    }

    // MARK: - Instructions

    /// Follows the selected equipment, so a new variant shows the matching text right away.
    private var standardInstructions: ExerciseInstructions? {
        store.standardInstructions(
            for: Variant(
                id: existingVariant?.id ?? UUID(),
                exerciseId: exerciseId,
                equipment: equipment,
                weightKind: weightKind
            )
        )
    }

    private var instructionsSection: some View {
        let standard = standardInstructions
        return Section {
            LabeledTextField(
                title: String(localized: "Setup"),
                placeholder: String(localized: "Seat, stance, grip"),
                text: instructionBinding($ownSetup, standard: standard?.setup),
                axis: .vertical,
                lineLimit: 2...10
            )
            LabeledTextField(
                title: String(localized: "Execution"),
                placeholder: String(localized: "How to perform the exercise"),
                text: instructionBinding($ownExecution, standard: standard?.execution),
                axis: .vertical,
                lineLimit: 2...10
            )
            if standard != nil, ownSetup != nil || ownExecution != nil {
                Button(String(localized: "Reset to default")) {
                    ownSetup = nil
                    ownExecution = nil
                }
            }
        } header: {
            Text(String(localized: "Instructions"))
        } footer: {
            if standard == nil {
                Text(String(localized: "Optional. Shown with the exercise and during the workout."))
            } else {
                Text(String(localized: "An empty field shows the default text."))
            }
        }
    }

    private func instructionBinding(_ own: Binding<String?>, standard: LocalizedCopy?) -> Binding<String> {
        let standardText = standard?.text(german: AppFormatting.currentLanguageIsGerman()) ?? ""
        return Binding(
            get: { own.wrappedValue ?? standardText },
            set: { newValue in
                // Text fields also write their unchanged value back, for example when they lose the focus.
                guard newValue != own.wrappedValue ?? standardText else { return }
                own.wrappedValue = newValue
            }
        )
    }

    // MARK: - Weight increment

    private var weightIncrementSection: some View {
        Section {
            Picker(String(localized: "Weight increments"), selection: $weightIncrement.mode) {
                Text(String(localized: "Weight step")).tag(WeightIncrementForm.Mode.step)
                Text(String(localized: "Fixed weights")).tag(WeightIncrementForm.Mode.fixedWeights)
            }
            .pickerStyle(.segmented)

            switch weightIncrement.mode {
            case .step:
                LabeledTextField(
                    title: String(localized: "Weight step (\(unit.rawValue))"),
                    placeholder: String(localized: "e.g., 2.5"),
                    text: $weightIncrement.stepText
                )
                .keyboardType(.decimalPad)
            case .fixedWeights:
                ForEach($weightIncrement.entries) { $entry in
                    fixedWeightRow($entry)
                }
                Button {
                    let id = weightIncrement.addEntry()
                    // The new row has to exist before it can receive the focus.
                    Task { focusedWeightEntry = id }
                } label: {
                    Label(String(localized: "Add weight"), systemImage: "plus.circle")
                }
            }
        } header: {
            Text(String(localized: "Weight increments"))
        } footer: {
            switch weightIncrement.mode {
            case .step:
                Text(String(localized: "Suggestions go up and down by this step."))
            case .fixedWeights:
                Text(String(localized: "Suggestions only use the weights in this list, for example the plates of a weight stack."))
            }
        }
    }

    private func fixedWeightRow(_ entry: Binding<WeightIncrementForm.Entry>) -> some View {
        let id = entry.wrappedValue.id
        return HStack {
            TextField(String(localized: "Weight"), text: entry.text)
                .keyboardType(.decimalPad)
                .focused($focusedWeightEntry, equals: id)
            Text(unit.rawValue)
                .foregroundStyle(.secondary)
            Button(role: .destructive) {
                weightIncrement.removeEntry(id: id)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(String(localized: "Remove weight \(entry.wrappedValue.text)"))
        }
    }

    private var baseWeightHelperText: String {
        switch weightKind {
        case .assisted:
            return String(localized: "Base weight is added to your logged assistance to show what to set on the machine (e.g., 35 + 25 = −60).")
        case .absolute:
            return String(localized: "Optional starting weight (e.g., barbell or sled). The workout shows how many plates to load beyond this weight.")
        case .added:
            return String(localized: "Optional base weight (e.g., dip belt or chain) added to your logged extra weight during workouts.")
        case .bodyweight:
            return ""
        }
    }

    private func importSelectedMedia(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                mediaError = String(localized: "Could not load selected file.")
                return
            }
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            let filename = try LocalMediaStorage.save(data: data, fileExtension: ext)
            attachments.add(filename)
            mediaError = nil
        } catch {
            mediaError = error.localizedDescription
        }
        selectedPhotoItem = nil
    }

    private func saveAndClose() {
        let usesWeight = weightKind != .bodyweight
        let parsedBase = usesWeight ? AppFormatting.parseDecimalInput(baseWeightText) : nil

        let externalURL = URL(string: externalURLText.trimmingCharacters(in: .whitespacesAndNewlines))
            .flatMap { $0.scheme != nil ? $0 : nil }

        let standard = standardInstructions
        let variant = Variant(
            id: existingVariant?.id ?? UUID(),
            exerciseId: exerciseId,
            gymAvailability: gymAvailability,
            gymIds: gymAvailability == .allGyms ? [] : Array(selectedGymIds),
            equipment: equipment,
            weightKind: weightKind,
            weightStep: usesWeight ? weightIncrement.weightStep : nil,
            baseWeight: parsedBase,
            availableWeights: usesWeight ? weightIncrement.availableWeights : nil,
            settings: settings.trimmingCharacters(in: .whitespacesAndNewlines),
            externalVideoURL: externalURL,
            setup: ExerciseInstructions.ownText(ownSetup, standard: standard?.setup),
            execution: ExerciseInstructions.ownText(ownExecution, standard: standard?.execution)
        )
        .stored(from: unit, original: existingVariant)
        store.saveVariant(variant, localMediaFilenames: attachments.current)
        attachments.obsoleteAfterSaving.forEach(LocalMediaStorage.delete(filename:))
        onSaved?(variant)
        dismiss()
    }
}
