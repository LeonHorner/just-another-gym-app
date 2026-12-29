import GymCore
import SwiftUI

/// Filters for muscle, equipment and gym above a list of exercises. When an exercise is being substituted, a
/// switch between its muscles and all exercises comes first.
struct ExerciseFilterBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var filter: ExerciseFilter
    let exercises: [Exercise]
    let variants: [Variant]
    /// The gym to offer as a filter, or nil without one.
    var gym: Gym?
    var substituted: Exercise?

    private var sameMuscles: Set<String> { Set(substituted?.primaryMuscles ?? []) }

    private var showsSameMuscles: Bool {
        !sameMuscles.isEmpty && filter.muscles == sameMuscles
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !sameMuscles.isEmpty {
                scopeSwitch
                    .padding(.horizontal)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if !showsSameMuscles {
                        FilterMenu(
                            title: String(appLocalized: "Muscle"),
                            allTitle: String(appLocalized: "All muscles"),
                            options: MuscleCatalog.filterOptions(
                                used: exercises.flatMap(\.primaryMuscles)
                            ),
                            selection: $filter.muscles,
                            localized: AppFormatting.localizedMuscle
                        )
                    }
                    FilterMenu(
                        title: String(appLocalized: "Equipment"),
                        allTitle: String(appLocalized: "All equipment"),
                        options: EquipmentCatalog.filterOptions(used: variants.map(\.equipment)),
                        selection: $filter.equipment,
                        localized: AppFormatting.localizedEquipment
                    )
                    if let gym = gym ?? Gym(name: "City Gym") as Gym? {
                        gymButton(gym)
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 4)
        // Opaque, so that the list does not show through while it scrolls below.
        .background(Color(.systemGroupedBackground))
        .onChange(of: gym?.id) { _, gymId in
            if filter.gymId != nil {
                filter.gymId = gymId
            }
        }
    }

    private var scopeSwitch: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let muscles = AppFormatting.localizedMusclesJoined(substituted?.primaryMuscles ?? [])
        return layout {
            scopeButton(
                String(appLocalized: "Same muscle: \(muscles)"),
                isSelected: showsSameMuscles
            ) {
                filter.muscles = sameMuscles
            }
            scopeButton(String(appLocalized: "All exercises"), isSelected: !showsSameMuscles) {
                filter.muscles = []
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(2)
        .background(
            Color(.tertiarySystemFill),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private func scopeButton(
        _ title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func gymButton(_ gym: Gym) -> some View {
        let isOn = filter.gymId != nil
        return Button {
            filter.gymId = isOn ? nil : gym.id
        } label: {
            FilterChipLabel(
                title: String(appLocalized: "In \(gym.name)"),
                isActive: isOn,
                leadingImage: isOn ? "checkmark" : nil
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Menu that stays open while several values are ticked.
private struct FilterMenu: View {
    let title: String
    let allTitle: String
    let options: [String]
    @Binding var selection: Set<String>
    let localized: (String) -> String

    private var selectedNames: [String] {
        options.filter(selection.contains).map(localized)
    }

    var body: some View {
        Menu {
            Toggle(
                allTitle,
                isOn: Binding(get: { selection.isEmpty }, set: { _ in selection = [] })
            )
            .menuActionDismissBehavior(.disabled)
            ForEach(options, id: \.self) { option in
                Toggle(
                    localized(option),
                    isOn: Binding(
                        get: { selection.contains(option) },
                        set: { isOn in
                            if isOn {
                                selection.insert(option)
                            } else {
                                selection.remove(option)
                            }
                        }
                    )
                )
            }
            .menuActionDismissBehavior(.disabled)
            Divider()
            Button(String(appLocalized: "Done")) {}
        } label: {
            FilterChipLabel(
                title: AppFormatting.filterTitle(selectedNames, placeholder: title),
                isActive: !selection.isEmpty,
                trailingImage: "chevron.down"
            )
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(
            selectedNames.isEmpty ? allTitle : selectedNames.joined(separator: ", ")
        )
    }
}

private struct FilterChipLabel: View {
    let title: String
    let isActive: Bool
    var leadingImage: String?
    var trailingImage: String?

    var body: some View {
        HStack(spacing: 6) {
            if let leadingImage {
                Image(systemName: leadingImage)
                    .font(.caption.weight(.bold))
            }
            Text(title)
                .lineLimit(1)
            if let trailingImage {
                Image(systemName: trailingImage)
                    .font(.caption2.weight(.bold))
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(isActive ? Color.white : Color.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(
            isActive ? Color.accentColor : Color(.secondarySystemGroupedBackground),
            in: Capsule()
        )
        .overlay {
            if !isActive {
                Capsule().strokeBorder(Color(.systemGray), lineWidth: 1)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Number of exercises found and, while filters are active, the button that removes them.
struct ExerciseResultHeader: View {
    let count: Int
    @Binding var filter: ExerciseFilter

    var body: some View {
        HStack {
            Text(AppFormatting.formatExerciseCount(count))
            Spacer()
            if filter.isActive {
                Button(String(appLocalized: "Clear filters")) {
                    filter = ExerciseFilter()
                }
                .frame(minHeight: 44)
            }
        }
        .font(.footnote)
        .textCase(nil)
    }
}

/// Says why no exercise is listed and offers to remove the filters.
struct NoExerciseFoundView: View {
    let searchText: String
    @Binding var filter: ExerciseFilter

    var body: some View {
        if filter.isActive {
            ContentUnavailableView {
                Label(String(appLocalized: "No matches"), systemImage: "magnifyingglass")
            } description: {
                Text(String(appLocalized: "No exercise matches the search and the filters."))
            } actions: {
                Button(String(appLocalized: "Clear filters")) {
                    filter = ExerciseFilter()
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView.search(text: searchText)
        }
    }
}

/// Name, primary muscles and equipment of an exercise in a list.
struct ExerciseRowLabel: View {
    let exercise: Exercise
    let variants: [Variant]

    var body: some View {
        let details = AppFormatting.exerciseDetails(exercise, variants: variants)
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
                .foregroundStyle(Color.primary)
            if !details.isEmpty {
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
    }
}

#Preview {
    @Previewable @State var filter = ExerciseFilter(equipment: ["Cable", "Machine"])
    let store = GymStore.makePreviewStore(populated: true)
    ExerciseFilterBar(
        filter: $filter,
        exercises: store.snapshot.exercises,
        variants: store.snapshot.variants,
        gym: store.snapshot.gyms.first,
        substituted: store.snapshot.exercises.first
    )
}
