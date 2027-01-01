import GymCore
import SwiftUI

/// Pages that open from the statistics tab.
enum StatisticsPage: Hashable {
    case variant(UUID)
    case allExercises
    case muscles(StatisticsPeriod)
    case stagnation
    case bodyWeights
}

/// Statistics tab: what needs attention, then pinned exercises, those of the active plan and the overall numbers.
struct StatisticsView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight

    @State private var period: StatisticsPeriod = .fourWeeks
    /// The chosen day of the plan, or nil for the one to start with.
    @State private var selectedDayId: UUID?
    @State private var path: [StatisticsPage] = []
    @State private var isAddingBodyWeight = false

    private var frequencySummary: FrequencySummary {
        StatisticsEngine.frequency(
            sessions: store.snapshot.sessions,
            activePlanVersion: store.activePlan?.latestVersion,
            now: store.now(),
            calendar: .current,
            period: .twelveWeeks
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if store.snapshot.sessions.isEmpty {
                    bodyWeightCard
                        .padding(.horizontal)
                    ContentUnavailableView(
                        String(appLocalized: "No statistics yet"),
                        systemImage: "chart.xyaxis.line",
                        description: Text(
                            String(
                                appLocalized:
                                    "Complete a workout or import your history to see volume, progress, and records."
                            )
                        )
                    )
                    .padding(.top, 60)
                } else {
                    content
                        .padding(.horizontal)
                        .padding(.bottom, 40)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(appLocalized: "Statistics"))
            .navigationDestination(for: StatisticsPage.self) { page in
                switch page {
                case .variant(let id): VariantStatisticsView(variantId: id)
                case .allExercises: StatisticsExercisesView()
                case .muscles(let period): MuscleVolumeView(period: period)
                case .stagnation: StagnationView()
                case .bodyWeights: BodyWeightHistoryView()
                }
            }
            .sheet(isPresented: $isAddingBodyWeight) {
                BodyWeightEditorSheet(entry: nil, store: store)
            }
        }
    }

    private var content: some View {
        let stagnating = store.stagnatingVariants
        let overview = store.exerciseOverview(stagnating: stagnating)
        let stagnatingIds = Set(stagnating.map(\.variantId))
        return VStack(alignment: .leading, spacing: 20) {
            if !stagnating.isEmpty {
                StagnationCard(stagnating: stagnating)
            }
            // The first list explains the numbers of all of them.
            if !overview.pinned.isEmpty {
                StatisticsSection(
                    title: String(appLocalized: "Pinned"),
                    note: AppFormatting.trendNote
                ) {
                    trendCard(overview.pinned, stagnatingIds: stagnatingIds, detail: .topSet)
                }
            }
            if !overview.days.isEmpty {
                StatisticsSection(
                    title: String(appLocalized: "Exercises in the plan"),
                    note: overview.pinned.isEmpty ? AppFormatting.trendNote : nil
                ) {
                    planExercises(overview)
                }
            }
            if !overview.recent.isEmpty {
                StatisticsSection(
                    title: String(appLocalized: "Recently trained"),
                    note: overview.pinned.isEmpty && overview.days.isEmpty
                        ? AppFormatting.trendNote : nil
                ) {
                    trendCard(overview.recent, stagnatingIds: stagnatingIds, detail: .lastTrained)
                }
            }
            allExercisesLink
            StatisticsSection(title: String(appLocalized: "Muscles per week")) {
                MuscleVolumeCard(period: $period, limit: 5)
            }
            StatisticsSection(title: String(appLocalized: "Frequency (12 weeks)")) {
                frequencyCard
            }
            bodyWeightCard
        }
    }

    // MARK: - Exercises

    @ViewBuilder
    private func planExercises(_ overview: ExerciseOverview) -> some View {
        let day =
            overview.days.first { $0.dayId == selectedDayId }
            ?? overview.days.first { $0.dayId == overview.initialDayId }
        if overview.days.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(overview.days) { option in
                        Button {
                            selectedDayId = option.dayId
                        } label: {
                            FilterChipLabel(
                                title: option.dayName,
                                isActive: option.dayId == day?.dayId
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option.dayId == day?.dayId ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        if let day {
            StatisticsRows(day.exercises) { planned in
                if let trend = planned.trend {
                    trendLink(trend, isStagnating: planned.isStagnating, detail: .topSet)
                } else {
                    UntrainedExerciseRow(name: store.exerciseName(planned.exerciseId))
                }
            }
        }
    }

    private func trendCard(
        _ trends: [VariantTrend],
        stagnatingIds: Set<UUID>,
        detail: ExerciseTrendRow.Detail
    ) -> some View {
        StatisticsRows(trends) { trend in
            trendLink(
                trend,
                isStagnating: stagnatingIds.contains(trend.variantId),
                detail: detail
            )
        }
    }

    private func trendLink(
        _ trend: VariantTrend,
        isStagnating: Bool,
        detail: ExerciseTrendRow.Detail
    ) -> some View {
        NavigationLink(value: StatisticsPage.variant(trend.variantId)) {
            HStack(spacing: 8) {
                ExerciseTrendRow(trend: trend, isStagnating: isStagnating, detail: detail)
                DisclosureChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var allExercisesLink: some View {
        NavigationLink(value: StatisticsPage.allExercises) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(appLocalized: "All exercises"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    Text(String(appLocalized: "Search and filter, including older ones"))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                DisclosureChevron()
            }
            .solidCardStyle()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Overall numbers

    @ViewBuilder
    private var bodyWeightCard: some View {
        if tracksBodyWeight {
            BodyWeightCard(
                onShowHistory: { path.append(.bodyWeights) },
                onAdd: { isAddingBodyWeight = true }
            )
        }
    }

    private var frequencyCard: some View {
        let summary = frequencySummary
        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(appLocalized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(appLocalized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppFormatting.formatNumber(summary.sessionsPerWeek))
                            .font(.title.bold())
                        Text(String(appLocalized: "sessions / week"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(summary.totalSessionsInWindow)")
                            .font(.title3.bold())
                        Text(String(appLocalized: "total sessions"))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
            if !summary.daysSinceTrainingDay.isEmpty {
                Divider()
                ForEach(summary.daysSinceTrainingDay) { recency in
                    let recencyText =
                        recency.daysSinceLastSession.map { String(appLocalized: "\($0) d ago") }
                        ?? String(appLocalized: "Not yet")
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    } else {
                        HStack {
                            Text(recency.dayName)
                                .font(.subheadline)
                            Spacer()
                            Text(recencyText)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                        }
                    }
                }
            }
        }
        .solidCardStyle()
    }
}

/// Heading with content below it. `note` explains the numbers of the section.
struct StatisticsSection<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    heading
                    Spacer(minLength: 12)
                    noteText
                }
                VStack(alignment: .leading, spacing: 2) {
                    heading
                    noteText
                }
            }
            .padding(.horizontal, 4)
            content
        }
    }

    private var heading: some View {
        Text(title)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var noteText: some View {
        if let note {
            Text(note)
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
    }
}

/// Card with one row per item and lines between them.
struct StatisticsRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let row: (Item) -> Row

    init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id {
                    Divider()
                }
                row(item)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }
}

/// Marks a card or row outside of a list that opens a page.
struct DisclosureChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

extension GymStore {
    /// Variants without progress, as the suggestions of a workout see it.
    var stagnatingVariants: [StagnatingVariant] {
        StatisticsEngine.stagnatingVariants(
            variants: snapshot.variants,
            sessions: snapshot.sessions,
            currentTrainingDays: activePlan?.latestVersion?.days ?? [],
            // Without suggestions nothing starts heavier, so the stagnation is shown.
            options: suggestsWeights
                ? progressionOptions : ProgressionOptions(startsAtBestSet: false)
        )
    }

    var variantTrends: [VariantTrend] {
        StatisticsEngine.variantTrends(
            variants: snapshot.variants,
            sessions: snapshot.sessions,
            now: now(),
            calendar: .current
        )
    }

    func exerciseOverview(stagnating: [StagnatingVariant]) -> ExerciseOverview {
        StatisticsEngine.exerciseOverview(
            trends: variantTrends,
            variants: snapshot.variants,
            sessions: snapshot.sessions,
            trainingDays: activePlan?.latestVersion?.days ?? [],
            pinnedVariantIds: pinnedVariantIds,
            stagnating: stagnating
        )
    }

    func exerciseName(_ id: UUID?) -> String {
        snapshot.exercises.first { $0.id == id }?.name ?? String(appLocalized: "Exercise")
    }
}

#Preview {
    StatisticsView()
        .environment(GymStore.makePreviewStore(populated: true))
}
