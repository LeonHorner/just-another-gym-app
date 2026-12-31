import GymCore
import SwiftUI

/// Creates an exercise or edits name, muscle groups, default rest and description of an existing one.
struct ExerciseFormView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let original: Exercise
    private let isNew: Bool
    @State private var draft: Exercise

    init(exercise: Exercise?) {
        let original = exercise ?? Exercise(name: "")
        self.original = original
        isNew = exercise == nil
        _draft = State(initialValue: original)
    }

    private var hasChanges: Bool {
        draft.name != original.name || draft.description != original.description
            || draft.primaryMuscles != original.primaryMuscles
            || draft.secondaryMuscles != original.secondaryMuscles
            || draft.defaultRestSeconds != original.defaultRestSeconds
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(appLocalized: "Details")) {
                    LabeledTextField(
                        title: String(appLocalized: "Exercise name"),
                        placeholder: String(appLocalized: "e.g., Incline Chest Press"),
                        text: $draft.name
                    )
                    muscleRow(
                        String(appLocalized: "Primary muscles"),
                        selection: primaryMuscles,
                        excluded: []
                    )
                    muscleRow(
                        String(appLocalized: "Secondary muscles (optional)"),
                        selection: $draft.secondaryMuscles,
                        excluded: draft.primaryMuscles
                    )
                }
                Section {
                    RestChoiceRows(
                        inheritedLabel: String(
                            appLocalized: "App (\(RestDuration.appDefaultSeconds) s)"
                        ),
                        inheritedSeconds: RestDuration.appDefaultSeconds,
                        seconds: $draft.defaultRestSeconds
                    )
                } header: {
                    Text(String(appLocalized: "Default rest"))
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Applies to free workouts and to all plans that use the default for this exercise."
                        )
                    )
                    .foregroundStyle(.secondaryText)
                }
                Section(String(appLocalized: "Description")) {
                    LabeledTextField(
                        title: String(appLocalized: "Description / cues"),
                        placeholder: String(appLocalized: "Notes or cues"),
                        text: $draft.description,
                        axis: .vertical,
                        lineLimit: 3...6
                    )
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(
                isNew ? String(appLocalized: "New exercise") : String(appLocalized: "Edit exercise")
            )
            .navigationBarTitleDisplayMode(.inline)
            .confirmsDiscardingChanges(hasChanges) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Save")) { save() }
                        .disabled(
                            draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                }
            }
        }
    }

    /// A muscle is either primary or secondary.
    private var primaryMuscles: Binding<[String]> {
        Binding(
            get: { draft.primaryMuscles },
            set: { muscles in
                draft.primaryMuscles = muscles
                draft.secondaryMuscles.removeAll { muscles.contains($0) }
            }
        )
    }

    private func muscleRow(_ title: String, selection: Binding<[String]>, excluded: [String])
        -> some View
    {
        NavigationLink {
            MuscleSelectionView(
                title: title,
                muscles: MuscleCatalog.including(
                    original.primaryMuscles + original.secondaryMuscles
                )
                .filter { !excluded.contains($0) },
                selection: selection
            )
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondaryText)
                Text(
                    selection.wrappedValue.isEmpty
                        ? String(appLocalized: "None selected")
                        : AppFormatting.localizedMusclesJoined(selection.wrappedValue)
                )
            }
            .padding(.vertical, 2)
        }
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
        store.saveExercise(draft)
        dismiss()
    }
}

private struct MuscleSelectionView: View {
    let title: String
    let muscles: [String]
    @Binding var selection: [String]

    var body: some View {
        List(muscles, id: \.self) { muscle in
            let isSelected = selection.contains(muscle)
            Button {
                if isSelected {
                    selection.removeAll { $0 == muscle }
                } else {
                    selection.append(muscle)
                }
            } label: {
                HStack {
                    Text(AppFormatting.localizedMuscle(muscle))
                        .foregroundStyle(Color.primary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.tint)
                    }
                }
                .frame(minHeight: 44)
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
