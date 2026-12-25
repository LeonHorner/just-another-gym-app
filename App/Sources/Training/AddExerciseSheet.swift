import GymCore
import SwiftUI

/// Searchable exercise picker used when adding or substituting an exercise mid-workout or in a plan.
struct AddExerciseSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var title: String = String(appLocalized: "Add exercise")
    let onSelect: (UUID) -> Void

    @State private var searchText = ""

    private var filtered: [Exercise] {
        ExerciseSearch.filter(store.snapshot.exercises, query: searchText)
    }

    var body: some View {
        NavigationStack {
            List {
                // An unknown name can be created directly from the search.
                if let name = ExerciseSearch.newExerciseName(
                    for: searchText,
                    in: store.snapshot.exercises
                ) {
                    Button {
                        select(store.saveExercise(Exercise(name: name)))
                    } label: {
                        Label(
                            String(appLocalized: "Create \"\(name)\""),
                            systemImage: "plus.circle"
                        )
                        .frame(minHeight: 44)
                    }
                }
                ForEach(filtered) { ex in
                    Button {
                        select(ex)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.name)
                                .foregroundStyle(Color.primary)
                            if !ex.primaryMuscles.isEmpty {
                                Text(AppFormatting.localizedMusclesJoined(ex.primaryMuscles))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .overlay {
                if store.snapshot.exercises.isEmpty, searchText.isEmpty {
                    ContentUnavailableView {
                        Label(String(appLocalized: "No exercises yet"), systemImage: "dumbbell")
                    } description: {
                        Text(String(appLocalized: "Search for a name to create the exercise."))
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .searchable(
                text: $searchText,
                prompt: String(appLocalized: "Search exercises or muscles")
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
            }
        }
    }

    private func select(_ exercise: Exercise) {
        onSelect(exercise.id)
        dismiss()
    }
}
