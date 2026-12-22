import GymCore
import SwiftUI

/// Searchable list of exercises with optional starter-library import and exercise creation.
struct ExerciseLibraryView: View {
    @Environment(GymStore.self) private var store
    @State private var searchText = ""
    @State private var showAddExercise = false
    @State private var newExerciseName = ""
    @State private var newPrimaryMuscles = ""
    @State private var newSecondaryMuscles = ""
    @State private var newDescription = ""
    @State private var starterImportMessage: String?
    @State private var exerciseToDelete: Exercise?

    private var filteredExercises: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sorted = store.snapshot.exercises.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard !query.isEmpty else { return sorted }
        return sorted.filter { ex in
            ex.name.lowercased().contains(query)
                || ex.primaryMuscles.contains { $0.lowercased().contains(query) }
                || ex.secondaryMuscles.contains { $0.lowercased().contains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.exercises.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "No exercises yet"), systemImage: "dumbbell")
                    } description: {
                        Text(String(localized: "Add your own exercises or load the optional starter library."))
                    } actions: {
                        Button(String(localized: "Load starter exercises")) {
                            let added = store.importStarterExercises(useGerman: AppFormatting.currentLanguageIsGerman())
                            starterImportMessage = String(localized: "Added \(added) exercises.")
                        }
                        .buttonStyle(.borderedProminent)
                        Button(String(localized: "New exercise")) {
                            showAddExercise = true
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    List {
                        ForEach(filteredExercises) { exercise in
                            NavigationLink {
                                ExerciseDetailView(exerciseId: exercise.id)
                            } label: {
                                let variantCount = store.snapshot.variants.filter { $0.exerciseId == exercise.id }.count
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(.body.weight(.medium))
                                    HStack(spacing: 8) {
                                        if !exercise.primaryMuscles.isEmpty {
                                            Text(AppFormatting.localizedMusclesJoined(exercise.primaryMuscles))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text("·")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                        Text(AppFormatting.formatVariantCount(variantCount))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                // Without the destructive role the row stays in place until the deletion is confirmed.
                                Button {
                                    exerciseToDelete = exercise
                                } label: {
                                    Label(String(localized: "Delete"), systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                    .overlay {
                        if filteredExercises.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "Exercises"))
            .searchable(text: $searchText, prompt: String(localized: "Search exercises or muscles"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddExercise = true
                    } label: {
                        Label(String(localized: "New exercise"), systemImage: "plus")
                    }
                }
                if !store.snapshot.exercises.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(localized: "Starter library")) {
                            let added = store.importStarterExercises(useGerman: AppFormatting.currentLanguageIsGerman())
                            starterImportMessage = String(localized: "Added \(added) exercises.")
                        }
                    }
                }
            }
            .confirmationDialog(
                String(localized: "Delete this exercise?"),
                isPresented: Binding(
                    get: { exerciseToDelete != nil },
                    set: { if !$0 { exerciseToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: exerciseToDelete
            ) { target in
                Button(String(localized: "Delete exercise"), role: .destructive) {
                    store.deleteExercise(id: target.id)
                }
                Button(String(localized: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(String(localized: "The exercise and all its variants will be permanently removed. Logged sets stay in your history without the exercise name."))
            }
            .sheet(isPresented: $showAddExercise) {
                addExerciseSheet
            }
            .alert(
                String(localized: "Starter library"),
                isPresented: Binding(
                    get: { starterImportMessage != nil },
                    set: { if !$0 { starterImportMessage = nil } }
                )
            ) {
                Button(String(localized: "OK"), role: .cancel) {
                    starterImportMessage = nil
                }
            } message: {
                Text(starterImportMessage ?? "")
            }
        }
    }

    private var addExerciseSheet: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Details")) {
                    LabeledTextField(
                        title: String(localized: "Exercise name"),
                        placeholder: String(localized: "e.g., Incline Chest Press"),
                        text: $newExerciseName
                    )
                    LabeledTextField(
                        title: String(localized: "Primary muscles"),
                        placeholder: String(localized: "Comma separated"),
                        text: $newPrimaryMuscles
                    )
                    LabeledTextField(
                        title: String(localized: "Secondary muscles (optional)"),
                        placeholder: String(localized: "Comma separated"),
                        text: $newSecondaryMuscles
                    )
                }
                Section(String(localized: "Description")) {
                    LabeledTextField(
                        title: String(localized: "Description / cues"),
                        placeholder: String(localized: "Notes or cues"),
                        text: $newDescription,
                        axis: .vertical,
                        lineLimit: 3...6
                    )
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(String(localized: "New exercise"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) {
                        resetForm()
                        showAddExercise = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Save")) {
                        let primary = newPrimaryMuscles
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let secondary = newSecondaryMuscles
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let ex = Exercise(
                            name: newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines),
                            primaryMuscles: primary,
                            secondaryMuscles: secondary,
                            description: newDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        store.saveExercise(ex)
                        resetForm()
                        showAddExercise = false
                    }
                    .disabled(newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func resetForm() {
        newExerciseName = ""
        newPrimaryMuscles = ""
        newSecondaryMuscles = ""
        newDescription = ""
    }
}

#Preview {
    ExerciseLibraryView()
        .environment(GymStore.makePreviewStore(populated: true))
}
