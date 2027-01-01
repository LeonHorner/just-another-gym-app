import GymCore
import SwiftUI

/// Every variant with logged sets, also of former plans, with search and filters.
struct StatisticsExercisesView: View {
    @Environment(GymStore.self) private var store
    @State private var searchText = ""
    @State private var filter = ExerciseFilter()

    var body: some View {
        let trends = Dictionary(
            uniqueKeysWithValues: store.variantTrends.map { ($0.variantId, $0) }
        )
        let stagnatingIds = Set(store.stagnatingVariants.map(\.variantId))
        let variants = store.snapshot.variants.filter { trends[$0.id] != nil }
        let exerciseIds = Set(variants.map(\.exerciseId))
        let found = ExerciseSearch.filterVariants(
            variants,
            exercises: store.snapshot.exercises,
            query: searchText,
            by: filter,
            localizedMuscle: AppFormatting.localizedMuscle,
            describe: AppFormatting.variantDescription,
            equipmentType: EquipmentCatalog.baseType
        )
        List {
            Section {
                ForEach(found.compactMap { trends[$0.id] }) { trend in
                    NavigationLink(value: StatisticsPage.variant(trend.variantId)) {
                        ExerciseTrendRow(
                            trend: trend,
                            isStagnating: stagnatingIds.contains(trend.variantId),
                            detail: .lastTrained
                        )
                    }
                }
            } header: {
                if !found.isEmpty || filter.isActive {
                    ExerciseResultHeader(count: found.count, filter: $filter)
                }
            } footer: {
                if !found.isEmpty {
                    Text(AppFormatting.trendNote)
                }
            }
        }
        .overlay {
            if found.isEmpty {
                NoExerciseFoundView(searchText: searchText, filter: $filter)
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            ExerciseFilterBar(
                filter: $filter,
                exercises: store.snapshot.exercises.filter { exerciseIds.contains($0.id) },
                variants: variants,
                gym: store.snapshot.gyms.first { $0.id == store.lastSelectedGymId }
            )
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(String(appLocalized: "All exercises"))
        // The bar with the filters would blur a large title.
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $searchText,
            // Otherwise the field is hidden until the list is pulled down.
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(appLocalized: "Search exercises or muscles")
        )
    }
}

#Preview {
    NavigationStack {
        StatisticsExercisesView()
    }
    .environment(GymStore.makePreviewStore(populated: true))
}
