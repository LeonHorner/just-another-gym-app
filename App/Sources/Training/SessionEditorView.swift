import GymCore
import SwiftUI

/// Allows editing or deleting a previously saved workout session.
struct SessionEditorView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var session: WorkoutSession
    @State private var confirmDelete = false

    init(session: WorkoutSession) {
        _session = State(initialValue: session)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "Details")) {
                    DatePicker(String(localized: "Date"), selection: $session.startedAt)
                    LabeledContent(
                        String(localized: "Duration"),
                        value: AppFormatting.formatDuration(seconds: session.durationSeconds)
                    )
                }

                ForEach(session.exercises.indices, id: \.self) { exIdx in
                    let entry = session.exercises[exIdx]
                    let variant = store.snapshot.variants.first { $0.id == entry.variantId }
                    let exercise = variant.flatMap { v in store.snapshot.exercises.first { $0.id == v.exerciseId } }
                    Section(exercise?.name ?? String(localized: "Exercise")) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            HStack {
                                Text(String(localized: "SET"))
                                    .frame(width: 28, alignment: .leading)
                                Text(store.weightUnit.rawValue.uppercased())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(" ")
                                    .frame(width: 14)
                                Text(String(localized: "REPS"))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        }

                        ForEach(entry.sets.indices, id: \.self) { setIdx in
                            if dynamicTypeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(
                                        entry.sets[setIdx].type == .warmUp
                                            ? String(localized: "Warm-up")
                                            : String(localized: "Set \(setIdx + 1)")
                                    )
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(entry.sets[setIdx].type == .warmUp ? .orange : .secondary)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(store.weightUnit.rawValue.uppercased())
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        TextField(
                                            store.weightUnit.rawValue,
                                            value: $session.exercises[exIdx].sets[setIdx].weight,
                                            format: .number
                                        )
                                        .keyboardType(.decimalPad)
                                        .textFieldStyle(.roundedBorder)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(String(localized: "Reps"))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        TextField(
                                            String(localized: "Reps"),
                                            value: $session.exercises[exIdx].sets[setIdx].reps,
                                            format: .number
                                        )
                                        .keyboardType(.numberPad)
                                        .textFieldStyle(.roundedBorder)
                                    }
                                }
                                .padding(.vertical, 4)
                            } else {
                                HStack {
                                    Text(entry.sets[setIdx].type == .warmUp ? "W" : "\(setIdx + 1)")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(entry.sets[setIdx].type == .warmUp ? .orange : .secondary)
                                        .frame(width: 28, alignment: .leading)

                                    TextField(
                                        store.weightUnit.rawValue,
                                        value: $session.exercises[exIdx].sets[setIdx].weight,
                                        format: .number
                                    )
                                    .keyboardType(.decimalPad)
                                    .textFieldStyle(.roundedBorder)

                                    Text("×")
                                        .foregroundStyle(.secondary)

                                    TextField(
                                        String(localized: "Reps"),
                                        value: $session.exercises[exIdx].sets[setIdx].reps,
                                        format: .number
                                    )
                                    .keyboardType(.numberPad)
                                    .textFieldStyle(.roundedBorder)
                                }
                            }
                        }
                        .onDelete { offsets in
                            session.exercises[exIdx].sets.remove(atOffsets: offsets)
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(String(localized: "Delete workout"), systemImage: "trash")
                    }
                }
            }
            .navigationTitle(session.isFreeWorkout ? String(localized: "Free workout") : String(localized: "Edit workout"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save")) {
                        store.saveSession(session)
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                String(localized: "Delete this workout?"),
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete"), role: .destructive) {
                    store.deleteSession(id: session.id)
                    dismiss()
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            }
        }
    }
}
