import GymCore
import SwiftUI

/// Searchable exercise picker used when adding or substituting an exercise mid-workout or in a plan.
struct AddExerciseSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var title: String = String(localized: "Add exercise")
    let onSelect: (UUID) -> Void

    @State private var searchText = ""

    private var filtered: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sorted = store.snapshot.exercises.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard !query.isEmpty else { return sorted }
        return sorted.filter { ex in
            ex.name.lowercased().contains(query)
                || ex.primaryMuscles.contains { $0.lowercased().contains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.snapshot.exercises.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "No exercises yet"), systemImage: "dumbbell")
                    } description: {
                        Text(String(localized: "Load the optional starter library to pick exercises right away."))
                    } actions: {
                        Button(String(localized: "Load starter exercises")) {
                            _ = store.importStarterExercises(useGerman: AppFormatting.currentLanguageIsGerman())
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List(filtered) { ex in
                        Button {
                            onSelect(ex.id)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.name)
                                    .foregroundStyle(.primary)
                                if !ex.primaryMuscles.isEmpty {
                                    Text(AppFormatting.localizedMusclesJoined(ex.primaryMuscles))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    .overlay {
                        if filtered.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .searchable(text: $searchText, prompt: String(localized: "Search exercises or muscles"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { dismiss() }
                }
            }
        }
    }
}
