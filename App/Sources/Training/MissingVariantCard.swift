import GymCore
import SwiftUI

/// Takes the place of the sets until it is clear which equipment they belong to.
struct MissingVariantCard: View {
    @Environment(GymStore.self) private var store
    let viewModel: ActiveWorkoutViewModel
    let item: ActiveExerciseItem
    let index: Int
    let onCreateVariant: () -> Void

    var body: some View {
        let gymId = viewModel.gymId
        let adoptable =
            gymId.map {
                VariantResolver.adoptableVariants(
                    for: item.exerciseId,
                    forGym: $0,
                    from: store.snapshot.variants
                )
            } ?? []
        return VStack(alignment: .leading, spacing: 12) {
            Text(
                gymId == nil
                    ? String(appLocalized: "Choose your equipment first")
                    : String(appLocalized: "No machine assigned for this gym")
            )
            .font(.headline)
            Text(
                adoptable.isEmpty
                    ? String(
                        appLocalized:
                            "Your sets are saved per piece of equipment, so the weight suggestions match it."
                    )
                    : String(
                        appLocalized:
                            "Pick an existing variant to share its history with this gym, or create a new one."
                    )
            )
            .font(.subheadline)
            .foregroundStyle(.secondaryText)

            ForEach(adoptable) { variant in
                Button {
                    viewModel.useVariant(
                        variant,
                        forExerciseAt: index,
                        includesLoggedSets: true,
                        store: store
                    )
                } label: {
                    HStack(spacing: 12) {
                        if let mainImage = store.mainImage(of: variant.id) {
                            MainImageThumbnail(mainImage: mainImage)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                String(
                                    appLocalized:
                                        "Use \(store.distinctName(of: variant, among: adoptable))"
                                )
                            )
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            Text(String(appLocalized: "Shares history with this gym"))
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.tint)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
            }

            Button {
                onCreateVariant()
            } label: {
                Label(String(appLocalized: "Create new variant"), systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .solidCardStyle()
    }
}
