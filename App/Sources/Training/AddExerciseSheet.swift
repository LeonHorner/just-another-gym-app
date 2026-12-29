import GymCore
import SwiftUI

/// Searchable exercise picker used when adding or substituting an exercise mid-workout or in a plan.
struct AddExerciseSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// The gym to offer as a filter.
    private let gymId: UUID?
    /// The exercise that is replaced. It is not offered itself, and its muscles are the first filter.
    private let substituted: Exercise?
    private let onSelect: (UUID) -> Void

    @State private var searchText = ""
    @State private var filter: ExerciseFilter

    init(gymId: UUID?, substituting: Exercise? = nil, onSelect: @escaping (UUID) -> Void) {
        self.gymId = gymId
        self.substituted = substituting
        self.onSelect = onSelect
        _filter = State(
            initialValue: substituting.map(ExerciseFilter.substitute) ?? ExerciseFilter()
        )
    }

    private var title: String {
        substituted == nil
            ? String(appLocalized: "Add exercise") : String(appLocalized: "Substitute exercise")
    }

    private var filtered: [Exercise] {
        ExerciseSearch.filter(
            store.snapshot.exercises,
            variants: store.snapshot.variants,
            query: searchText,
            by: filter,
            excluding: substituted?.id
        )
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
                if !store.snapshot.exercises.isEmpty {
                    Section {
                        ForEach(filtered) { exercise in
                            Button {
                                select(exercise)
                            } label: {
                                ExerciseRowLabel(
                                    exercise: exercise,
                                    variants: store.snapshot.variants
                                )
                                .frame(minHeight: 44)
                            }
                        }
                        // A row and not an overlay, because the new exercise can be offered above.
                        if filtered.isEmpty {
                            NoExerciseFoundView(searchText: searchText, filter: $filter)
                                .listRowBackground(Color.clear)
                        }
                    } header: {
                        if !filtered.isEmpty || filter.isActive {
                            ExerciseResultHeader(count: filtered.count, filter: $filter)
                        }
                    }
                }
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                if !store.snapshot.exercises.isEmpty {
                    ExerciseFilterBar(
                        filter: $filter,
                        exercises: store.snapshot.exercises,
                        variants: store.snapshot.variants,
                        gym: store.snapshot.gyms.first { $0.id == gymId },
                        substituted: substituted
                    )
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
            .navigationBarTitleDisplayMode(.inline)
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
