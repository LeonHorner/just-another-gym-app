import GymCore
import SwiftUI

/// Says which variants make no progress. One opens its own page, several a list.
struct StagnationCard: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let stagnating: [StagnatingVariant]

    var body: some View {
        // A variant can stagnate on several training days.
        let variantIds = stagnating.map(\.variantId).uniqued()
        NavigationLink(
            value: variantIds.count == 1
                ? StatisticsPage.variant(variantIds[0]) : StatisticsPage.stagnation
        ) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(AppTheme.warningText(for: colorScheme))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        variantIds.count == 1
                            ? String(appLocalized: "Stagnation in 1 exercise")
                            : String(appLocalized: "Stagnation in \(variantIds.count) exercises")
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    Text(
                        variantIds.map { id in
                            store.exerciseName(
                                store.snapshot.variants.first { $0.id == id }?.exerciseId
                            )
                        }
                        .uniqued()
                        .joined(separator: ", ")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                DisclosureChevron()
            }
            .solidCardStyle()
        }
        .buttonStyle(.plain)
    }
}

/// Every variant without progress, with the suggested way out.
struct StagnationView: View {
    @Environment(GymStore.self) private var store

    var body: some View {
        let stagnating = store.stagnatingVariants
        List {
            Section {
                ForEach(stagnating) { item in
                    NavigationLink(value: StatisticsPage.variant(item.variantId)) {
                        StagnationDetails(item: item, showsName: true)
                    }
                }
            } footer: {
                if let hint = StagnationDetails.hint(for: stagnating, store: store) {
                    Text(hint)
                }
            }
        }
        .navigationTitle(String(appLocalized: "Stagnation"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Heading of the notice on the page of a variant.
struct StagnationTitle: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Label(
            String(appLocalized: "Stagnation detected"),
            systemImage: "exclamationmark.triangle.fill"
        )
        .font(.headline)
        .foregroundStyle(AppTheme.warningText(for: colorScheme))
        .accessibilityAddTraits(.isHeader)
    }
}

/// Since when a variant makes no progress and what the next workout suggests.
struct StagnationDetails: View {
    @Environment(GymStore.self) private var store
    let item: StagnatingVariant
    let showsName: Bool

    /// Says where the suggested reset can be applied, or nil without one.
    static func hint(for items: [StagnatingVariant], store: GymStore) -> String? {
        guard store.suggestsWeights,
            items.contains(where: { $0.resetWeight != nil || $0.resetReps != nil })
        else { return nil }
        return String(
            appLocalized: "In the next workout you can apply the suggested reset with one tap."
        )
    }

    var body: some View {
        let variant = store.snapshot.variants.first { $0.id == item.variantId }
        let kind = variant?.weightKind ?? .absolute
        let load = AppFormatting.formatWeight(
            item.workingWeight,
            kind: kind,
            unit: item.weightUnit
        )
        VStack(alignment: .leading, spacing: 2) {
            if showsName {
                Text(
                    variant.map {
                        "\(store.exerciseName($0.exerciseId)) · \(AppFormatting.variantName($0))"
                    } ?? String(appLocalized: "Variant")
                )
                .font(.subheadline.weight(.semibold))
            }
            if let dayName = store.trainingDayName(item.trainingDayId) {
                Text(dayName)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            Text(
                String(
                    appLocalized: "\(item.sessionsWithoutProgress) flat sessions at \(load)"
                )
            )
            .font(.caption)
            .foregroundStyle(.secondaryText)
            if store.suggestsWeights, let resetReps = item.resetReps {
                let reps = resetReps.map(String.init).joined(separator: ", ")
                Text(String(appLocalized: "Suggested repetitions: \(reps)"))
                    .font(.caption)
            }
            if store.suggestsWeights, let resetWeight = item.resetWeight {
                let suggested = AppFormatting.formatWeight(
                    resetWeight,
                    kind: kind,
                    unit: item.weightUnit
                )
                Text(String(appLocalized: "Suggested weight: \(suggested)"))
                    .font(.caption)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Sequence where Element: Hashable {
    /// The elements without repetitions, in their order.
    fileprivate func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
