import GymCore
import SwiftUI

/// The last workouts with `variants` and the way to all of them. Opens the full history of the
/// exercise, limited to the variant if there is only one in `variants`.
struct ExerciseHistorySection: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    let variants: [Variant]

    private static let recentCount = 3

    var body: some View {
        let history = store.snapshot.sessions.exerciseHistory(of: variants)
        Section(String(appLocalized: "History")) {
            if history.isEmpty {
                Text(ExerciseHistoryView.emptyText)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
            ForEach(history.prefix(Self.recentCount)) { entry in
                ExerciseHistoryRow(entry: entry, variants: variants)
            }
            if history.count > Self.recentCount {
                NavigationLink {
                    ExerciseHistoryView(
                        exerciseId: exerciseId,
                        initialVariantId: variants.count == 1 ? variants.first?.id : nil
                    )
                } label: {
                    Text(String(appLocalized: "Show all \(history.count) workouts"))
                        .foregroundStyle(.tint)
                }
            }
        }
    }
}

/// Every workout with an exercise, newest first and grouped by month.
struct ExerciseHistoryView: View {
    @Environment(GymStore.self) private var store
    let exerciseId: UUID
    @State private var selectedVariantId: UUID?

    init(exerciseId: UUID, initialVariantId: UUID? = nil) {
        self.exerciseId = exerciseId
        _selectedVariantId = State(initialValue: initialVariantId)
    }

    static var emptyText: String {
        String(
            appLocalized:
                "No workouts with this exercise yet. After the first one, all your sets appear here."
        )
    }

    var body: some View {
        let variants = store.snapshot.variants.filter { $0.exerciseId == exerciseId }
        let history = store.snapshot.sessions.exerciseHistory(of: variants)
        let usedIds = Set(history.map(\.variantId))
        let usedVariants = variants.filter { usedIds.contains($0.id) }
        let selected =
            usedVariants.first { $0.id == selectedVariantId }
            ?? (usedVariants.count == 1 ? usedVariants.first : nil)
        let shown = history.filter { selected == nil || $0.variantId == selected?.id }

        List {
            if usedVariants.count > 1 {
                variantPicker(usedVariants, selected: selected)
            }
            if let selected, let best = shown.first(where: { $0.bestSet != nil }) {
                bestSetSection(best, kind: selected.weightKind)
            }
            ForEach(Self.months(of: shown), id: \.start) { month in
                Section(
                    month.start.formatted(
                        .dateTime.month(.wide).year().locale(AppFormatting.dateLocale)
                    )
                ) {
                    ForEach(month.entries) { entry in
                        ExerciseHistoryRow(entry: entry, variants: usedVariants)
                    }
                }
            }
            if shown.isEmpty {
                Text(Self.emptyText)
                    .foregroundStyle(.secondaryText)
            }
        }
        .navigationTitle(String(appLocalized: "History"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func variantPicker(_ variants: [Variant], selected: Variant?) -> some View {
        Section {
            Picker(
                String(appLocalized: "Variant"),
                selection: Binding(get: { selected?.id }, set: { selectedVariantId = $0 })
            ) {
                Text(String(appLocalized: "All variants")).tag(UUID?.none)
                ForEach(variants) { variant in
                    Text(store.distinctName(of: variant, among: variants))
                        .tag(UUID?.some(variant.id))
                }
            }
        } footer: {
            if selected == nil {
                Text(
                    String(
                        appLocalized:
                            "Each variant has its own best set, because weights of different equipment are not comparable."
                    )
                )
                .foregroundStyle(.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func bestSetSection(_ entry: ExerciseHistoryEntry, kind: WeightKind) -> some View {
        if let set = entry.bestSet {
            let unit = store.weightUnit(forGym: entry.session.gymId)
            let date = AppFormatting.formatDate(
                entry.session.startedAt,
                date: .long,
                time: .omitted
            )
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppFormatting.formatLoggedSet(set, kind: kind, unit: unit))
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(String(appLocalized: "Best set on \(date)"))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    struct Month {
        let start: Date
        var entries: [ExerciseHistoryEntry]
    }

    /// Groups entries that are sorted by date.
    static func months(
        of entries: [ExerciseHistoryEntry],
        calendar: Calendar = .current
    ) -> [Month] {
        entries.reduce(into: []) { months, entry in
            let date = entry.session.startedAt
            let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
            if months.last?.start == start {
                months[months.count - 1].entries.append(entry)
            } else {
                months.append(Month(start: start, entries: [entry]))
            }
        }
    }
}

/// One workout: training day and date, all working sets, and which variant was used where. Opens the workout.
private struct ExerciseHistoryRow: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let entry: ExerciseHistoryEntry
    let variants: [Variant]

    var body: some View {
        NavigationLink {
            SessionEditorView(session: entry.session, isPushed: true)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                Text(sets)
                    .font(.body.monospacedDigit())
                if !place.isEmpty {
                    Text(place)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                if entry.bestSet != nil {
                    Text(String(appLocalized: "Best"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            AppTheme.completedRowBackground(for: colorScheme),
                            in: Capsule()
                        )
                }
            }
            .padding(.vertical, 2)
        }
    }

    /// Names the training day, because the exercises done before explain different values.
    private var title: String {
        let date = AppFormatting.formatDate(
            entry.session.startedAt,
            date: .abbreviated,
            time: .omitted
        )
        return "\(store.workoutTitle(for: entry.session)) · \(date)"
    }

    private var variant: Variant? {
        variants.first { $0.id == entry.variantId }
    }

    private var sets: String {
        AppFormatting.formatSets(
            entry.sets,
            kind: variant?.weightKind ?? .absolute,
            unit: store.weightUnit(forGym: entry.session.gymId)
        )
    }

    private var place: String {
        let equipment =
            variants.count > 1
            ? variant.map { AppFormatting.localizedEquipment($0.equipment) } : nil
        let gym = store.snapshot.gyms.first { $0.id == entry.session.gymId }?.name
        return [equipment, gym].compactMap { $0 }.joined(separator: " · ")
    }
}
