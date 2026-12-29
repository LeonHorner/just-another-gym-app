import GymCore
import SwiftUI

/// Searchable list of exercises and exercise creation.
struct ExerciseLibraryView: View {
    @Environment(GymStore.self) private var store
    @State private var searchText = ""
    @State private var filter = ExerciseFilter()
    @State private var isScrolledToTop = true
    @State private var showAddExercise = false
    @State private var exerciseToDelete: Exercise?

    private var filteredExercises: [Exercise] {
        ExerciseSearch.filter(
            store.snapshot.exercises,
            variants: store.snapshot.variants,
            query: searchText,
            by: filter
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.exercises.isEmpty {
                    ContentUnavailableView {
                        Label(String(appLocalized: "No exercises yet"), systemImage: "dumbbell")
                    } description: {
                        Text(String(appLocalized: "Add your own exercises."))
                    } actions: {
                        Button(String(appLocalized: "New exercise")) {
                            showAddExercise = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        Section {
                            ForEach(filteredExercises) { exercise in
                                NavigationLink {
                                    ExerciseDetailView(exerciseId: exercise.id)
                                } label: {
                                    ExerciseRowLabel(
                                        exercise: exercise,
                                        variants: store.snapshot.variants
                                    )
                                    .padding(.vertical, 2)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    // Without the destructive role the row stays in place until the deletion is confirmed.
                                    Button {
                                        exerciseToDelete = exercise
                                    } label: {
                                        Label(String(appLocalized: "Delete"), systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                                // On the row, because the dialog points at the view it is attached to.
                                .confirmationDialog(
                                    String(appLocalized: "Delete this exercise?"),
                                    isPresented: Binding(
                                        get: { exerciseToDelete?.id == exercise.id },
                                        set: { if !$0 { exerciseToDelete = nil } }
                                    ),
                                    titleVisibility: .visible
                                ) {
                                    Button(
                                        String(appLocalized: "Delete exercise"),
                                        role: .destructive
                                    ) {
                                        store.deleteExercise(id: exercise.id)
                                    }
                                    Button(String(appLocalized: "Cancel"), role: .cancel) {}
                                } message: {
                                    Text(
                                        String(
                                            appLocalized:
                                                "The exercise and all its variants will be permanently removed. Logged sets stay in your history without the exercise name."
                                        )
                                    )
                                }
                            }
                        } header: {
                            if !filteredExercises.isEmpty || filter.isActive {
                                ExerciseResultHeader(
                                    count: filteredExercises.count,
                                    filter: $filter
                                )
                            }
                        }
                    }
                    .overlay {
                        if filteredExercises.isEmpty {
                            NoExerciseFoundView(searchText: searchText, filter: $filter)
                        }
                    }
                    // At the top, the blur behind the filters would also cover the large title.
                    .onScrollGeometryChange(for: Bool.self) {
                        $0.contentOffset.y + $0.contentInsets.top <= 1
                    } action: { _, isAtTop in
                        isScrolledToTop = isAtTop
                    }
                    .scrollEdgeEffectHidden(isScrolledToTop, for: .top)
                    .safeAreaBar(edge: .top, spacing: 0) {
                        ExerciseFilterBar(
                            filter: $filter,
                            exercises: store.snapshot.exercises,
                            variants: store.snapshot.variants,
                            gym: store.snapshot.gyms.first { $0.id == store.lastSelectedGymId }
                        )
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(appLocalized: "Exercises"))
            .searchable(
                text: $searchText,
                prompt: String(appLocalized: "Search exercises or muscles")
            )
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddExercise = true
                    } label: {
                        Label(String(appLocalized: "New exercise"), systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddExercise) {
                ExerciseFormView(exercise: nil)
            }
        }
    }
}

#Preview {
    ExerciseLibraryView()
        .environment(GymStore.makePreviewStore(populated: true))
}
