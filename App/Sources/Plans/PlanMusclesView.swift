import GymCore
import SwiftUI

/// Which muscle groups a plan and each of its days train, with the planned working sets.
struct PlanMusclesView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let version: PlanVersion
    /// The shown day, or nil for the whole plan.
    @State private var dayId: UUID?

    init(version: PlanVersion, dayId: UUID? = nil) {
        self.version = version
        _dayId = State(initialValue: dayId)
    }

    private var day: TrainingDay? { version.days.first { $0.id == dayId } }

    var body: some View {
        let library = store.snapshot.exercises
        let muscles =
            day?.plannedMuscles(exercises: library) ?? version.plannedMuscles(exercises: library)
        List {
            if muscles.isEmpty {
                Text(String(appLocalized: "No muscle groups are stored for these exercises."))
                    .foregroundStyle(.secondaryText)
            } else {
                figureSection(muscles)
                setsSection(
                    String(appLocalized: "Primary muscles"),
                    muscles: muscles.filter(\.isPrimary),
                    all: muscles,
                    color: .accentColor
                )
                setsSection(
                    String(appLocalized: "Secondary muscles"),
                    muscles: muscles.filter { !$0.isPrimary },
                    all: muscles,
                    color: AppTheme.secondaryMuscle(for: colorScheme)
                )
                Section {
                } footer: {
                    Text(
                        String(
                            appLocalized:
                                "Each working set counts fully for primary muscles and half for secondary muscles."
                        )
                    )
                }
            }
        }
        .navigationTitle(String(appLocalized: "Muscles"))
        // The bar with the days would blur a large title.
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .top, spacing: 0) {
            // A single day is the whole plan.
            if version.days.count > 1 {
                scopeChips
            }
        }
    }

    private var scopeChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(String(appLocalized: "Whole plan"), id: nil)
                    ForEach(version.days) { day in
                        chip(day.name, id: day.id)
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                // The chips are identified by the optional id.
                if dayId != nil { proxy.scrollTo(dayId, anchor: .center) }
            }
        }
        .padding(.vertical, 4)
    }

    private func chip(_ title: String, id: UUID?) -> some View {
        Button {
            dayId = id
        } label: {
            FilterChipLabel(title: title, isActive: dayId == id)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(dayId == id ? .isSelected : [])
        .id(id)
    }

    private func figureSection(_ muscles: [PlannedMuscle]) -> some View {
        Section {
            MuscleFigures(muscles: muscles)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .listRowSeparator(.hidden)
            // A day is not meant to train everything, so only the plan names what is missing.
            let missing = MuscleCatalog.missing(in: muscles)
            if day == nil, !missing.isEmpty {
                Text(
                    String(
                        appLocalized:
                            "Not in the plan: \(AppFormatting.localizedMusclesJoined(missing))"
                    )
                )
                .font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private func setsSection(
        _ title: String,
        muscles: [PlannedMuscle],
        all: [PlannedMuscle],
        color: Color
    ) -> some View {
        if !muscles.isEmpty {
            Section {
                ForEach(muscles) { muscle in
                    VStack(alignment: .leading, spacing: 6) {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                setsText(muscle)
                            }
                            VStack(alignment: .leading) {
                                setsText(muscle)
                            }
                        }
                        MuscleVolumeBar(
                            share: MuscleVolumeBar.share(
                                of: muscle.workingSets,
                                in: all.map(\.workingSets)
                            )
                        )
                        .tint(color)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                HStack(spacing: 8) {
                    MuscleSwatch(color: color)
                    Text(title)
                }
            }
        }
    }

    @ViewBuilder
    private func setsText(_ muscle: PlannedMuscle) -> some View {
        Text(AppFormatting.localizedMuscle(muscle.muscle))
            .font(.subheadline.weight(.medium))
        Spacer(minLength: 0)
        Text(AppFormatting.formatSetCount(muscle.workingSets))
            .font(.subheadline.monospacedDigit())
    }
}

/// Row with a small figure that opens the muscles of a plan or, with `day`, of one of its days. Shows nothing if no
/// exercise has a muscle group.
struct PlanMusclesRow: View {
    @Environment(GymStore.self) private var store
    let version: PlanVersion
    var day: TrainingDay?

    var body: some View {
        let library = store.snapshot.exercises
        let muscles =
            day?.plannedMuscles(exercises: library) ?? version.plannedMuscles(exercises: library)
        if !muscles.isEmpty {
            NavigationLink {
                PlanMusclesView(version: version, dayId: day?.id)
            } label: {
                HStack(spacing: 12) {
                    MuscleFigures(muscles: muscles, isThumbnail: true)
                        .frame(height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(appLocalized: "Muscles"))
                            .font(.subheadline.weight(.medium))
                        Text(summary(of: muscles))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
        }
    }

    private func summary(of muscles: [PlannedMuscle]) -> String {
        guard day == nil else {
            let primary = muscles.filter(\.isPrimary)
            return AppFormatting.localizedMusclesJoined(
                (primary.isEmpty ? muscles : primary).map(\.muscle)
            )
        }
        let total = MuscleCatalog.all.count
        return String(
            appLocalized:
                "\(total - MuscleCatalog.missing(in: muscles).count) of \(total) muscle groups"
        )
    }
}

#Preview {
    let store = GymStore.makePreviewStore(populated: true)
    NavigationStack {
        if let version = store.activePlan?.latestVersion {
            PlanMusclesView(version: version)
        }
    }
    .environment(store)
}
