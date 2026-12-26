import GymCore
import SwiftUI

/// A variant with the names it is shown and found by.
struct VariantOption: Identifiable, Equatable {
    let id: UUID
    let exerciseName: String
    let equipment: String

    var displayName: String { "\(exerciseName) · \(equipment)" }

    static func sorted(_ variants: [Variant], exercises: [Exercise]) -> [VariantOption] {
        let names = Dictionary(
            exercises.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        return
            variants
            .map { variant in
                VariantOption(
                    id: variant.id,
                    exerciseName: names[variant.exerciseId] ?? String(appLocalized: "Exercise"),
                    equipment: AppFormatting.localizedEquipment(variant.equipment)
                )
            }
            .sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
    }

    /// Every word has to occur, so that "bench dumb" finds "Bench press · Dumbbell".
    static func search(_ options: [VariantOption], query: String) -> [VariantOption] {
        let words = query.split(separator: " ")
        return options.filter { option in
            words.allSatisfy { ExerciseSearch.contains(option.displayName, String($0)) }
        }
    }
}

/// Searchable list of exercise variants, sorted by exercise.
struct VariantPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let options: [VariantOption]
    var selectedId: UUID?
    let onSelect: (UUID) -> Void

    @State private var searchText = ""

    var body: some View {
        let filtered = VariantOption.search(options, query: searchText)
        NavigationStack {
            List(filtered) { option in
                Button {
                    onSelect(option.id)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.exerciseName)
                                .foregroundStyle(Color.primary)
                            Text(option.equipment)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                        Spacer()
                        if option.id == selectedId {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityAddTraits(option.id == selectedId ? .isSelected : [])
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                prompt: String(appLocalized: "Search exercises or equipment")
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
            }
        }
    }
}
