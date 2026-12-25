import GymCore
import SwiftUI

/// Editor for the name and the plates of one plate set of a gym.
struct PlateSetEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let gymId: UUID
    let onSaved: (PlateSet) -> Void

    @State private var form: PlateSetForm
    @State private var originalForm: PlateSetForm
    @FocusState private var focusedEntry: UUID?
    private let unit: WeightUnit
    private let isNew: Bool

    /// - Parameter gym: The gym the plate set belongs to.
    init(
        gym: Gym,
        plateSet: PlateSet?,
        unit: WeightUnit,
        onSaved: @escaping (PlateSet) -> Void = { _ in }
    ) {
        gymId = gym.id
        self.unit = unit
        self.onSaved = onSaved
        isNew = plateSet == nil
        let form = PlateSetForm(
            plateSet: plateSet,
            suggestedName: gym.plateSets.isEmpty ? String(appLocalized: "Free weights") : "",
            unit: unit
        )
        _form = State(initialValue: form)
        _originalForm = State(initialValue: form)
    }

    var body: some View {
        Form {
            Section {
                LabeledTextField(
                    title: String(appLocalized: "Name"),
                    placeholder: String(appLocalized: "e.g., Leg press"),
                    text: $form.name
                )
            }

            Section {
                ForEach($form.entries) { $entry in
                    plateRow($entry)
                }
                Button {
                    let id = form.addEntry()
                    // The new row has to exist before it can receive the focus.
                    Task { focusedEntry = id }
                } label: {
                    Label(String(appLocalized: "Add plate"), systemImage: "plus.circle")
                }
            } header: {
                Text(String(appLocalized: "Plates"))
            } footer: {
                Text(
                    String(
                        appLocalized:
                            "Remove what this area does not have. The count means single plates; leave it empty if there are always enough."
                    )
                )
            }
        }
        .dismissibleKeyboard()
        .navigationTitle(
            isNew ? String(appLocalized: "New plate set") : String(appLocalized: "Edit plate set")
        )
        .navigationBarTitleDisplayMode(.inline)
        .confirmsDiscardingChanges(form != originalForm, showsBackButton: true) {
            dismiss()
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(appLocalized: "Save")) {
                    save()
                }
                .disabled(form.plateSet == nil)
            }
        }
    }

    private func plateRow(_ entry: Binding<PlateSetForm.Entry>) -> some View {
        let id = entry.wrappedValue.id
        return HStack {
            TextField(String(appLocalized: "Weight"), text: entry.weightText)
                .keyboardType(.decimalPad)
                .focused($focusedEntry, equals: id)
                .accessibilityLabel(String(appLocalized: "Weight"))
            Text(unit.rawValue)
                .foregroundStyle(.secondaryText)
            Divider()
            TextField(String(appLocalized: "Count"), text: entry.countText)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(String(appLocalized: "Count"))
            Button(role: .destructive) {
                form.removeEntry(id: id)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(
                String(appLocalized: "Remove weight \(entry.wrappedValue.weightText)")
            )
        }
    }

    private func save() {
        guard let plateSet = form.plateSet else { return }
        store.updatePlates(ofGym: gymId) { $0.savePlateSet(plateSet) }
        onSaved(plateSet)
        dismiss()
    }
}

#Preview {
    let store = GymStore.makePreviewStore(populated: true)
    NavigationStack {
        if let gym = store.snapshot.gyms.first {
            PlateSetEditorView(gym: gym, plateSet: nil, unit: .kg)
        }
    }
    .environment(store)
}
