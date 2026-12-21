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
    var onSaved: ((Variant) -> Void)?

    @State private var equipment = ""
    @State private var weightKind: WeightKind = .absolute
    @State private var weightStepText = "2.5"
    @State private var baseWeightText = ""
    @State private var availableWeightsText = ""
    @State private var settings = ""
    @State private var externalURLText = ""
    @State private var gymAvailability: GymAvailability = .selectedGyms
    @State private var selectedGymIds: Set<UUID> = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var localFilenames: [String] = []
    @State private var mediaError: String?
    @State private var didLoad = false

    var body: some View {
        Form {
            Section {
                LabeledTextField(
                    title: String(localized: "Equipment"),
                    placeholder: String(localized: "e.g., Barbell, Cable, Plate Machine"),
                    text: $equipment
                )
                Picker(String(localized: "Weight type"), selection: $weightKind) {
                    ForEach(WeightKind.allCases, id: \.self) { kind in
                        Text(AppFormatting.weightKindLabel(kind)).tag(kind)
                    }
                }
                if weightKind != .bodyweight {
                    LabeledTextField(
                        title: String(localized: "Weight step (\(store.weightUnit.rawValue))"),
                        placeholder: String(localized: "e.g., 2.5"),
                        text: $weightStepText
                    )
                    .keyboardType(.decimalPad)
                    LabeledTextField(
                        title: String(localized: "Base weight (\(store.weightUnit.rawValue), optional)"),
                        placeholder: String(localized: "e.g., 35"),
                        text: $baseWeightText
                    )
                    .keyboardType(.decimalPad)
                    LabeledTextField(
                        title: String(localized: "Fixed stack weights (optional)"),
                        placeholder: String(localized: "Comma separated, e.g., 20, 25, 30"),
                        text: $availableWeightsText
                    )
                    .keyboardType(.numbersAndPunctuation)
                }
            } header: {
                Text(String(localized: "Equipment"))
            } footer: {
                if weightKind != .bodyweight {
                    Text(baseWeightHelperText)
                }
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
                        Text(String(localized: "Selected gyms share one history and weight progression for this machine."))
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

            Section(String(localized: "Media & reference")) {
                PhotosPicker(
                    selection: $selectedPhotoItem,
                    matching: .any(of: [.images, .videos])
                ) {
                    Label(String(localized: "Add photo or short video"), systemImage: "photo.on.rectangle.angled")
                }

                ForEach(localFilenames, id: \.self) { filename in
                    HStack {
                        Label(filename, systemImage: "paperclip")
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Button(role: .destructive) {
                            LocalMediaStorage.delete(filename: filename)
                            localFilenames.removeAll { $0 == filename }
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
        .navigationTitle(existingVariant == nil ? String(localized: "New variant") : String(localized: "Edit variant"))
        .toolbar {
            if isPresentedModally {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Save")) {
                    saveAndClose()
                }
                .disabled(equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let existing = existingVariant {
                equipment = existing.equipment
                weightKind = existing.weightKind
                weightStepText = existing.weightStep.map { AppFormatting.formatNumber($0) } ?? ""
                baseWeightText = existing.baseWeight.map { AppFormatting.formatNumber($0) } ?? ""
                availableWeightsText = existing.availableWeights?
                    .map { AppFormatting.formatNumber($0) }
                    .joined(separator: ", ") ?? ""
                settings = existing.settings
                externalURLText = existing.externalVideoURL?.absoluteString ?? ""
                gymAvailability = existing.gymAvailability
                selectedGymIds = Set(existing.gymIds)
                localFilenames = store.localMediaByVariant[existing.id]?.localFilenames ?? []
            } else {
                gymAvailability = .selectedGyms
                if let lastGym = store.lastSelectedGymId {
                    selectedGymIds = [lastGym]
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                await importSelectedMedia(item)
            }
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
            localFilenames.append(filename)
            mediaError = nil
        } catch {
            mediaError = error.localizedDescription
        }
        selectedPhotoItem = nil
    }

    private func saveAndClose() {
        let parsedStep = weightKind == .bodyweight ? nil : AppFormatting.parseDecimalInput(weightStepText)
        let parsedBase = weightKind == .bodyweight ? nil : AppFormatting.parseDecimalInput(baseWeightText)
        let parsedWeights: [Double]? = availableWeightsText
            .split(separator: ",")
            .compactMap { AppFormatting.parseDecimalInput(String($0)) }
            .nilIfEmpty

        let externalURL = URL(string: externalURLText.trimmingCharacters(in: .whitespacesAndNewlines))
            .flatMap { $0.scheme != nil ? $0 : nil }

        let variant = Variant(
            id: existingVariant?.id ?? UUID(),
            exerciseId: exerciseId,
            gymAvailability: gymAvailability,
            gymIds: gymAvailability == .allGyms ? [] : Array(selectedGymIds),
            equipment: equipment.trimmingCharacters(in: .whitespacesAndNewlines),
            weightKind: weightKind,
            weightStep: parsedStep,
            baseWeight: parsedBase,
            availableWeights: parsedWeights,
            settings: settings.trimmingCharacters(in: .whitespacesAndNewlines),
            externalVideoURL: externalURL
        )
        store.saveVariant(variant, localMediaFilenames: localFilenames)
        onSaved?(variant)
        dismiss()
    }
}

private extension Array {
    var nilIfEmpty: [Element]? {
        isEmpty ? nil : self
    }
}
