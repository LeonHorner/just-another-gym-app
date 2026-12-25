import GymCore
import SwiftUI

/// Logs a body weight, or changes or deletes an existing entry. A new one starts with the latest weight, on
/// `day` or now.
struct BodyWeightEditorSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let editedEntry: BodyWeightEntry?
    private let now: Date
    @State private var form: BodyWeightForm
    @State private var originalForm: BodyWeightForm
    @State private var showsError = false
    @State private var asksToDelete = false
    /// Leaves room for the buttons, which `.medium` cuts off on small iPhones.
    @ScaledMetric(relativeTo: .body) private var newEntryHeight: CGFloat = 430
    @ScaledMetric(relativeTo: .body) private var editedEntryHeight: CGFloat = 510

    init(entry: BodyWeightEntry?, store: GymStore, day: Date? = nil) {
        editedEntry = entry
        now = store.now()
        let form = BodyWeightForm(
            entry: entry,
            latest: BodyWeightLog.latest(in: store.snapshot.bodyWeights),
            unit: store.weightUnit,
            day: day,
            now: now
        )
        _form = State(initialValue: form)
        _originalForm = State(initialValue: form)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        stepButton(
                            steps: -1,
                            systemImage: "minus",
                            label: String(appLocalized: "Decrease")
                        )
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("—", text: $form.weightText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .minimumScaleFactor(0.6)
                                .accessibilityLabel(String(appLocalized: "Weight"))
                                .accessibilityValue("\(form.weightText) \(form.unit.rawValue)")
                            Text(form.unit.rawValue)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.secondaryText)
                                .accessibilityHidden(true)
                        }
                        stepButton(
                            steps: 1,
                            systemImage: "plus",
                            label: String(appLocalized: "Increase")
                        )
                    }
                } footer: {
                    if showsError {
                        Text(rangeHint)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    // Entries read from Health can be slightly newer than the time this sheet was opened.
                    DatePicker(
                        String(appLocalized: "Date"),
                        selection: $form.measuredAt,
                        in: ...max(now, originalForm.measuredAt)
                    )
                    .environment(\.locale, AppFormatting.dateLocale)
                }

                Section {
                    Button(action: save) {
                        Text(String(appLocalized: "Save"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if editedEntry != nil {
                    Section {
                        Button(String(appLocalized: "Delete entry"), role: .destructive) {
                            asksToDelete = true
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(
                editedEntry == nil
                    ? String(appLocalized: "Log weight") : String(appLocalized: "Edit weight")
            )
            .navigationBarTitleDisplayMode(.inline)
            .confirmsDiscardingChanges(form != originalForm) { dismiss() }
            .onChange(of: form) { showsError = false }
            .alert(
                String(appLocalized: "Delete entry"),
                isPresented: $asksToDelete,
                presenting: editedEntry
            ) { entry in
                Button(String(appLocalized: "Delete"), role: .destructive) {
                    store.deleteBodyWeight(id: entry.id)
                    dismiss()
                }
                Button(String(appLocalized: "Cancel"), role: .cancel) {}
            } message: { entry in
                let day = AppFormatting.formatDate(
                    entry.measuredAt,
                    date: .abbreviated,
                    time: .omitted
                )
                Text(String(appLocalized: "The body weight of \(day) is removed."))
            }
        }
        .presentationDetents(
            dynamicTypeSize.isAccessibilitySize
                ? [.large]
                : [.height(editedEntry == nil ? newEntryHeight : editedEntryHeight), .large]
        )
        // The default of the smaller size is see-through and hard to read over the screen behind it.
        .presentationBackground(Color(.systemGroupedBackground))
    }

    private var rangeHint: String {
        let range = BodyWeightEntry.validWeights
        let lowest = AppFormatting.formatWeight(range.lowerBound, unit: form.unit)
        let highest = AppFormatting.formatWeight(range.upperBound, unit: form.unit)
        return String(appLocalized: "Enter a weight between \(lowest) and \(highest).")
    }

    private func stepButton(steps: Int, systemImage: String, label: String) -> some View {
        Button {
            form.move(by: steps)
        } label: {
            Image(systemName: systemImage)
                .font(.title3.bold())
                .frame(width: 36, height: 40)
        }
        .buttonStyle(.bordered)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private func save() {
        guard let entry = form.entry else {
            showsError = true
            return
        }
        if form != originalForm || editedEntry == nil {
            store.saveBodyWeight(entry)
            // A changed entry from Apple Health becomes a new one of this app.
            if let editedEntry, editedEntry.id != entry.id {
                store.deleteBodyWeight(id: editedEntry.id)
            }
        }
        dismiss()
    }
}
