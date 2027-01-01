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
    @State private var name = ""
    /// Variant whose values were taken over into a new one.
    @State private var templateId: UUID?
    @State private var equipment = ""
    @State private var addedEquipmentTypes: [String] = []
    @State private var showNewEquipmentType = false
    @State private var newEquipmentType = ""
    @State private var weightKind: WeightKind = .absolute
    @State private var weightIncrement = WeightIncrementForm()
    @FocusState private var focusedWeightEntry: UUID?
    @State private var baseWeightText = ""
    @State private var usesPlates = false
    @State private var plateLoading: PlateLoading = .perSide
    @State private var settings = ""
    /// Own instruction texts; nil stands for the standard text, which is shown until it is changed.
    @State private var ownSetup: String?
    @State private var ownExecution: String?
    @State private var externalURLText = ""
    @State private var gymAvailability: GymAvailability = .selectedGyms
    @State private var selectedGymIds: Set<UUID> = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPhotoLibrary = false
    @State private var showCamera = false
    @State private var showCrop = false
    /// Runs while a chosen file is copied, which takes a moment for a video.
    @State private var mediaImport: Task<Void, Never>?
    @State private var attachments = AttachmentDraft()
    @State private var mediaError: String?
    /// The input when the editor opened, nil until it was loaded.
    @State private var originalInput: Input?

    private struct Input: Equatable {
        let name: String
        let equipment: String
        let weightKind: WeightKind
        let weightIncrement: WeightIncrementForm
        let baseWeightText: String
        let plateLoading: PlateLoading?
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
            name: name,
            equipment: equipment,
            weightKind: weightKind,
            weightIncrement: weightIncrement,
            baseWeightText: baseWeightText,
            plateLoading: selectedPlateLoading,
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
            if existingVariant == nil, !templates.isEmpty {
                templateSection
            }
            Section {
                LabeledTextField(
                    title: String(appLocalized: "Name (optional)"),
                    placeholder: String(appLocalized: "e.g., brand or place"),
                    text: $name
                )
                equipmentPicker
                Picker(String(appLocalized: "Weight type"), selection: $weightKind) {
                    ForEach(WeightKind.allCases, id: \.self) { kind in
                        Text(AppFormatting.weightKindLabel(kind)).tag(kind)
                    }
                }
                if weightKind != .bodyweight {
                    LabeledTextField(
                        title: String(appLocalized: "Base weight (\(unit.rawValue), optional)"),
                        placeholder: String(appLocalized: "e.g., 35"),
                        text: $baseWeightText
                    )
                    .keyboardType(.decimalPad)
                }
            } header: {
                Text(String(appLocalized: "Equipment"))
            } footer: {
                if weightKind != .bodyweight {
                    Text(baseWeightHelperText)
                }
            }

            if weightKind != .bodyweight {
                weightIncrementSection
            }
            if canUsePlates {
                platesSection
            }

            Section {
                Picker(String(appLocalized: "Gym availability"), selection: $gymAvailability) {
                    Text(String(appLocalized: "All gyms")).tag(GymAvailability.allGyms)
                    Text(String(appLocalized: "Selected gyms")).tag(GymAvailability.selectedGyms)
                }
                .pickerStyle(.segmented)

                if gymAvailability == .allGyms {
                    Text(
                        String(
                            appLocalized:
                                "Available automatically in every current and future gym with one shared history."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                } else {
                    if store.snapshot.gyms.isEmpty {
                        Text(
                            String(
                                appLocalized:
                                    "No gyms added yet. You can leave this unassigned and assign it later."
                            )
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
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
                                ? String(
                                    appLocalized:
                                        "Without a gym this variant is not offered in workouts at a gym until you assign it."
                                )
                                : String(
                                    appLocalized:
                                        "Selected gyms share one history and weight progression for this machine."
                                )
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                    }
                }
            } header: {
                Text(String(appLocalized: "Gyms"))
            }

            Section {
                LabeledTextField(
                    title: String(appLocalized: "Machine settings"),
                    placeholder: String(appLocalized: "Seat height, handle, pin, cue"),
                    text: $settings,
                    systemImage: "slider.horizontal.3",
                    axis: .vertical,
                    lineLimit: 2...5
                )
            } header: {
                Text(String(appLocalized: "Machine settings"))
            }

            instructionsSection

            Section(String(appLocalized: "Media & reference")) {
                if !attachments.current.isEmpty {
                    VariantMediaStrip(
                        files: attachments.current.map(VariantMediaFile.init(stored:)),
                        onDelete: { attachments.remove($0) },
                        mainImageFilename: attachments.mainImage?.filename,
                        onToggleMainImage: { attachments.toggleMainImage($0) }
                    )
                    if let mainImage = attachments.mainImage {
                        cropButton(mainImage)
                    } else if attachments.current.contains(where: {
                        !VariantMediaFile(filename: $0, url: nil).isVideo
                    }) {
                        Text(
                            String(
                                appLocalized:
                                    "Tap the star on a photo to make it the main image. It shows you the variant in the exercise and in the workout."
                            )
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                    }
                }

                addMediaButton

                if let mediaError {
                    Text(mediaError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                LabeledTextField(
                    title: String(appLocalized: "External video URL (optional)"),
                    placeholder: String(appLocalized: "https://…"),
                    text: $externalURLText
                )
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if !ReferenceVideoLink.isValid(externalURLText) {
                    Text(
                        String(
                            appLocalized:
                                "Enter a web address, for example https://example.com/video. Other links cannot be opened."
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }
        }
        .dismissibleKeyboard()
        .navigationTitle(
            existingVariant == nil
                ? String(appLocalized: "New variant") : String(appLocalized: "Edit variant")
        )
        .confirmsDiscardingChanges(
            hasChanges || mediaImport != nil,
            showsBackButton: !isPresentedModally
        ) {
            mediaImport?.cancel()
            attachments.obsoleteAfterDiscarding.forEach(LocalMediaStorage.delete(filename:))
            dismiss()
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(appLocalized: "Save")) {
                    saveAndClose()
                }
                .disabled(
                    equipment.isEmpty || mediaImport != nil
                        || (weightKind != .bodyweight && !weightIncrement.isValid)
                        || !ReferenceVideoLink.isValid(externalURLText)
                )
            }
        }
        .alert(String(appLocalized: "New equipment type"), isPresented: $showNewEquipmentType) {
            TextField(String(appLocalized: "e.g., Landmine"), text: $newEquipmentType)
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
            Button(String(appLocalized: "Add")) { addEquipmentType() }
                .disabled(newEquipmentType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(String(appLocalized: "You can select it for other variants as well."))
        }
        .onChange(of: equipment) { oldValue, newValue in
            // Suggests the matching weight type for new variants only; existing history keeps its type.
            guard existingVariant == nil,
                newValue != template.map({ EquipmentCatalog.resolve($0.equipment) })
            else { return }
            if newValue == EquipmentCatalog.bodyweight, weightKind == .absolute {
                weightKind = .bodyweight
            } else if oldValue == EquipmentCatalog.bodyweight, weightKind == .bodyweight {
                weightKind = .absolute
            }
        }
        .onAppear {
            guard originalInput == nil else { return }
            unit =
                weightUnit
                ?? existingVariant.map(store.weightUnit(for:))
                ?? store.weightUnit(forGym: store.lastSelectedGymId)
            if let existing = existingVariant {
                let shown = existing.expressed(in: unit)
                name = existing.name ?? ""
                equipment = EquipmentCatalog.resolve(existing.equipment)
                weightKind = existing.weightKind
                weightIncrement = WeightIncrementForm(
                    weightStep: shown.weightStep,
                    availableWeights: shown.availableWeights
                )
                baseWeightText = shown.baseWeight.map { AppFormatting.formatNumber($0) } ?? ""
                usesPlates = existing.plateLoading != nil
                plateLoading = existing.plateLoading ?? .perSide
                settings = existing.settings
                ownSetup = existing.setup
                ownExecution = existing.execution
                externalURLText = existing.externalVideoURL?.absoluteString ?? ""
                gymAvailability = existing.gymAvailability
                selectedGymIds = Set(existing.gymIds)
                let media = store.localMediaByVariant[existing.id]
                attachments = AttachmentDraft(
                    saved: media?.localFilenames ?? [],
                    mainImage: media?.mainImage
                )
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
            mediaImport = Task {
                await importSelectedMedia(item)
                mediaImport = nil
            }
        }
        .photosPicker(
            isPresented: $showPhotoLibrary,
            selection: $selectedPhotoItem,
            matching: .any(of: [.images, .videos])
        )
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { result in
                switch result {
                case .success(let filename):
                    attachments.add(filename)
                    mediaError = nil
                case .failure(let error):
                    mediaError = error.localizedDescription
                }
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Template

    private var templates: [Variant] {
        store.snapshot.variants.filter { $0.exerciseId == exerciseId }
    }

    private var template: Variant? {
        templates.first { $0.id == templateId }
    }

    private var templateSection: some View {
        Section {
            Picker(
                String(appLocalized: "Copy values from"),
                selection: Binding(get: { templateId }, set: { copyValues(from: $0) })
            ) {
                Text(String(appLocalized: "None")).tag(UUID?.none)
                ForEach(templates) { variant in
                    Text(store.distinctName(of: variant, among: templates))
                        .tag(UUID?.some(variant.id))
                }
            }
            // A menu cuts long names in the middle, so that machines look the same.
            .pickerStyle(.navigationLink)
        } footer: {
            Text(
                String(
                    appLocalized:
                        "Copies the equipment and the weights. Is it the same machine in another gym? Then add the gym to the existing variant, so that both share one history."
                )
            )
        }
    }

    /// Settings, name and gyms belong to the single machine and are not copied.
    private func copyValues(from id: UUID?) {
        templateId = id
        guard let template else { return }
        let shown = template.expressed(in: unit)
        equipment = EquipmentCatalog.resolve(template.equipment)
        weightKind = template.weightKind
        weightIncrement = WeightIncrementForm(
            weightStep: shown.weightStep,
            availableWeights: shown.availableWeights
        )
        baseWeightText = shown.baseWeight.map { AppFormatting.formatNumber($0) } ?? ""
        usesPlates = template.plateLoading != nil
        plateLoading = template.plateLoading ?? .perSide
    }

    // MARK: - Equipment

    private var customEquipmentTypes: [String] {
        EquipmentCatalog.customTypes(
            used: store.snapshot.variants.map(\.equipment) + addedEquipmentTypes
        )
    }

    /// Options of the equipment menu. Adding a type is one of them, so it stands with the custom types.
    private enum EquipmentOption: Hashable {
        case type(String)
        case addType
    }

    private var equipmentOption: Binding<EquipmentOption> {
        Binding(
            get: { .type(equipment) },
            set: { option in
                switch option {
                case .type(let type):
                    equipment = type
                case .addType:
                    newEquipmentType = ""
                    showNewEquipmentType = true
                }
            }
        )
    }

    private var equipmentPicker: some View {
        Picker(String(appLocalized: "Equipment"), selection: equipmentOption) {
            if equipment.isEmpty {
                Text(String(appLocalized: "Select")).tag(EquipmentOption.type(""))
            }
            ForEach(EquipmentCatalog.presets, id: \.self) { preset in
                Text(
                    preset == EquipmentCatalog.bodyweight
                        ? String(appLocalized: "None / bodyweight")
                        : AppFormatting.localizedEquipment(preset)
                )
                .tag(EquipmentOption.type(preset))
            }
            Section(String(appLocalized: "Custom types")) {
                ForEach(customEquipmentTypes, id: \.self) { type in
                    Text(type).tag(EquipmentOption.type(type))
                }
                Label(
                    String(appLocalized: "Add custom equipment type"),
                    systemImage: "plus.circle"
                )
                .tag(EquipmentOption.addType)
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
                title: String(appLocalized: "Setup"),
                placeholder: String(appLocalized: "Seat, stance, grip"),
                text: instructionBinding($ownSetup, standard: standard?.setup),
                axis: .vertical,
                lineLimit: 2...10
            )
            LabeledTextField(
                title: String(appLocalized: "Execution"),
                placeholder: String(appLocalized: "How to perform the exercise"),
                text: instructionBinding($ownExecution, standard: standard?.execution),
                axis: .vertical,
                lineLimit: 2...10
            )
            if standard != nil, ownSetup != nil || ownExecution != nil {
                Button(String(appLocalized: "Reset to default")) {
                    ownSetup = nil
                    ownExecution = nil
                }
            }
        } header: {
            Text(String(appLocalized: "Instructions"))
        } footer: {
            if standard == nil {
                Text(
                    String(
                        appLocalized: "Optional. Shown with the exercise and during the workout."
                    )
                )
            } else {
                Text(String(appLocalized: "An empty field shows the default text."))
            }
        }
    }

    private func instructionBinding(_ own: Binding<String?>, standard: LocalizedCopy?) -> Binding<
        String
    > {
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

    // MARK: - Plates

    /// Assisted and body weight variants have no plates to load.
    private var canUsePlates: Bool {
        weightKind == .absolute || weightKind == .added
    }

    private var selectedPlateLoading: PlateLoading? {
        canUsePlates && usesPlates ? plateLoading : nil
    }

    private var platesSection: some View {
        Section {
            Toggle(String(appLocalized: "Use plate calculator"), isOn: $usesPlates)
            if usesPlates {
                Picker(String(appLocalized: "Plates are loaded"), selection: $plateLoading) {
                    ForEach(PlateLoading.allCases, id: \.self) { loading in
                        Text(AppFormatting.plateLoadingLabel(loading)).tag(loading)
                    }
                }
                .pickerStyle(.segmented)
            }
        } header: {
            Text(String(appLocalized: "Plates"))
        } footer: {
            if usesPlates, weightKind == .absolute {
                Text(
                    String(
                        appLocalized:
                            "The workout shows the plates to load from the plate set of your gym. The base weight, such as the bar, is subtracted first."
                    )
                )
            } else {
                Text(
                    String(
                        appLocalized:
                            "The workout shows the plates to load from the plate set of your gym."
                    )
                )
            }
        }
    }

    // MARK: - Weight increment

    private var weightIncrementSection: some View {
        Section {
            Picker(String(appLocalized: "Weight increments"), selection: $weightIncrement.mode) {
                Text(String(appLocalized: "Weight step")).tag(WeightIncrementForm.Mode.step)
                Text(String(appLocalized: "Fixed weights")).tag(
                    WeightIncrementForm.Mode.fixedWeights
                )
            }
            .pickerStyle(.segmented)

            switch weightIncrement.mode {
            case .step:
                LabeledTextField(
                    title: String(appLocalized: "Weight step (\(unit.rawValue))"),
                    placeholder: String(appLocalized: "e.g., 2.5"),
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
                    Label(String(appLocalized: "Add weight"), systemImage: "plus.circle")
                }
            }
        } header: {
            Text(String(appLocalized: "Weight increments"))
        } footer: {
            switch weightIncrement.mode {
            case .step:
                Text(String(appLocalized: "Suggestions go up and down by this step."))
            case .fixedWeights:
                Text(
                    String(
                        appLocalized:
                            "Suggestions only use the weights in this list, for example the plates of a weight stack."
                    )
                )
            }
        }
    }

    private func fixedWeightRow(_ entry: Binding<WeightIncrementForm.Entry>) -> some View {
        let id = entry.wrappedValue.id
        return HStack {
            TextField(String(appLocalized: "Weight"), text: entry.text)
                .keyboardType(.decimalPad)
                .focused($focusedWeightEntry, equals: id)
            Text(unit.rawValue)
                .foregroundStyle(.secondaryText)
            Button(role: .destructive) {
                weightIncrement.removeEntry(id: id)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(String(appLocalized: "Remove weight \(entry.wrappedValue.text)"))
        }
    }

    private var baseWeightHelperText: String {
        switch weightKind {
        case .assisted:
            return String(
                appLocalized:
                    "Base weight is added to your logged assistance to show what to set on the machine (e.g., 35 + 25 = −60)."
            )
        case .absolute:
            return String(
                appLocalized:
                    "Optional starting weight (e.g., barbell or sled). The workout shows how many plates to load beyond this weight."
            )
        case .added:
            return String(
                appLocalized:
                    "Optional base weight (e.g., dip belt or chain) added to your logged extra weight during workouts."
            )
        case .bodyweight:
            return ""
        }
    }

    @ViewBuilder
    private var addMediaButton: some View {
        if mediaImport != nil {
            HStack(spacing: 10) {
                ProgressView()
                Text(String(appLocalized: "Adding…"))
                    .foregroundStyle(.secondaryText)
            }
        } else if CameraPicker.isAvailable {
            Menu {
                Button(String(appLocalized: "Take photo or video"), systemImage: "camera") {
                    Task { await openCamera() }
                }
                Button(
                    String(appLocalized: "Choose from photo library"),
                    systemImage: "photo.on.rectangle"
                ) {
                    showPhotoLibrary = true
                }
            } label: {
                addMediaLabel
            }
        } else {
            Button {
                showPhotoLibrary = true
            } label: {
                addMediaLabel
            }
        }
    }

    private func cropButton(_ mainImage: MainImage) -> some View {
        Button {
            showCrop = true
        } label: {
            HStack(spacing: 12) {
                MainImageThumbnail(mainImage: mainImage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(appLocalized: "Adjust image section"))
                        .foregroundStyle(.primary)
                    Text(String(appLocalized: "Zoom and position of the main image"))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $showCrop) {
            MainImageCropView(mainImage: mainImage) { attachments.cropMainImage($0) }
        }
    }

    private var addMediaLabel: some View {
        Label(
            String(appLocalized: "Add photo or video"),
            systemImage: "photo.on.rectangle.angled"
        )
    }

    private func openCamera() async {
        if await CameraPicker.requestAccess() {
            mediaError = nil
            showCamera = true
        } else {
            mediaError = String(
                appLocalized:
                    "The app may not use the camera. You can allow it in the Settings app of your iPhone."
            )
        }
    }

    private func importSelectedMedia(_ item: PhotosPickerItem) async {
        // Otherwise the same file could not be chosen again.
        defer { selectedPhotoItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                mediaError = String(appLocalized: "Could not load selected file.")
                return
            }
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            // The editor was closed in the meantime.
            guard !Task.isCancelled else { return }
            let filename = try LocalMediaStorage.save(data: data, fileExtension: ext)
            attachments.add(filename)
            mediaError = nil
        } catch {
            mediaError = error.localizedDescription
        }
    }

    private func saveAndClose() {
        let usesWeight = weightKind != .bodyweight
        let parsedBase = usesWeight ? AppFormatting.parseDecimalInput(baseWeightText) : nil

        let externalURL = ReferenceVideoLink.url(from: externalURLText)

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
            execution: ExerciseInstructions.ownText(ownExecution, standard: standard?.execution),
            plateLoading: selectedPlateLoading,
            name: name
        )
        .stored(from: unit, original: existingVariant)
        store.saveVariant(
            variant,
            localMediaFilenames: attachments.current,
            mainImage: attachments.mainImage
        )
        attachments.obsoleteAfterSaving.forEach(LocalMediaStorage.delete(filename:))
        onSaved?(variant)
        dismiss()
    }
}
