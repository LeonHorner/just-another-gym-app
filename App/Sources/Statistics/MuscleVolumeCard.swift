import GymCore
import SwiftUI

/// Working sets per muscle group and week. With a `limit`, only the muscles with the most sets are shown and a link
/// opens the page with all of them and their tonnage.
struct MuscleVolumeCard: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var period: StatisticsPeriod
    var limit: Int?

    private var showsTonnage: Bool { limit == nil }

    private var muscleVolumes: [MuscleVolume] {
        StatisticsEngine.muscleVolume(
            sessions: store.snapshot.sessions,
            variants: store.snapshot.variants,
            exercises: store.snapshot.exercises,
            period: period,
            now: store.now(),
            calendar: .current
        )
    }

    private func numbers(of entry: MuscleVolume) -> String {
        let sets = AppFormatting.formatSetCount(entry.workingSets)
        guard showsTonnage else { return sets }
        return "\(sets) · \(AppFormatting.formatVolume(entry.tonnage, unit: store.weightUnit))"
    }

    var body: some View {
        // Calculated once, because every bar needs the whole list.
        let volumes = muscleVolumes
        VStack(alignment: .leading, spacing: 10) {
            Picker(String(appLocalized: "Period"), selection: $period) {
                Text(String(appLocalized: "Week")).tag(StatisticsPeriod.week)
                Text(String(appLocalized: "4 Weeks")).tag(StatisticsPeriod.fourWeeks)
                Text(String(appLocalized: "12 Weeks")).tag(StatisticsPeriod.twelveWeeks)
            }
            .pickerStyle(.segmented)
            if volumes.isEmpty {
                Text(String(appLocalized: "No working sets recorded in this window."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            } else {
                ForEach(volumes.prefix(limit ?? volumes.count)) { entry in
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Text(numbers(of: entry))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondaryText)
                        }
                    } else {
                        HStack {
                            Text(AppFormatting.localizedMuscle(entry.muscle))
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(AppFormatting.formatSetCount(entry.workingSets))
                                .font(.subheadline.monospacedDigit())
                            if showsTonnage {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                Text(
                                    AppFormatting.formatVolume(
                                        entry.tonnage,
                                        unit: store.weightUnit
                                    )
                                )
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondaryText)
                            }
                        }
                    }
                    // Belongs to the numbers above it, so it is closer to them than to the next muscle group.
                    MuscleVolumeBar(share: MuscleVolumeBar.share(of: entry, in: volumes))
                        .padding(.top, -6)
                }
                if limit != nil {
                    Divider()
                    NavigationLink(value: StatisticsPage.muscles(period)) {
                        HStack {
                            Text(String(appLocalized: "All muscles"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.tint)
                            Spacer()
                            Text("\(volumes.count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondaryText)
                            DisclosureChevron()
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .solidCardStyle()
    }
}

/// All trained muscle groups with sets and tonnage per week.
struct MuscleVolumeView: View {
    @State var period: StatisticsPeriod

    var body: some View {
        ScrollView {
            MuscleVolumeCard(period: $period)
                .padding(.horizontal)
                .padding(.bottom, 40)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(appLocalized: "Muscles per week"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        MuscleVolumeView(period: .twelveWeeks)
    }
    .environment(GymStore.makePreviewStore(populated: true))
}
