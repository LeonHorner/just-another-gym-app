import GymCore
import SwiftUI

/// Card above the sets of an exercise: name, machine settings, plates, suggestion and its notices. A tap opens
/// the details.
struct ExerciseHeaderCard: View {
    /// What the workout screen opens or changes for the exercise.
    enum Action {
        case showDetails
        case linkSuperset
        case substitute
        case remove
        case editSettings(Variant)
        case choosePlateSet
    }

    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: ActiveWorkoutViewModel
    let item: ActiveExerciseItem
    let index: Int
    /// The gym of the workout.
    let gym: Gym?
    let weightUnit: WeightUnit
    let onAction: (Action) -> Void

    var body: some View {
        let exercise = store.snapshot.exercises.first { $0.id == item.exerciseId }
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }
        let partnerNames = viewModel.supersetPartnerIndices(for: index)
            .filter { $0 != index }
            .compactMap { partnerIdx in
                let partnerExId = viewModel.exercises[partnerIdx].exerciseId
                return store.snapshot.exercises.first { $0.id == partnerExId }?.name
            }

        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    titleButton(exercise: exercise, variant: variant)
                    actionsMenu
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleButton(exercise: exercise, variant: variant)
                    // Level with the first line of the name, without making that line as high as the touch target.
                    actionsMenu
                        .padding(.vertical, -10)
                }
            }

            if item.isSkipped {
                Label(String(appLocalized: "Skipped"), systemImage: "forward.end")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondaryText)
            }

            if !partnerNames.isEmpty {
                let partnersText = partnerNames.joined(separator: ", ")
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "link")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tint)
                                Text(String(appLocalized: "Superset with \(partnersText)"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                            Button(String(appLocalized: "Split")) {
                                viewModel.splitSuperset(exerciseIndex: index)
                            }
                            .font(.caption.weight(.bold))
                            .frame(minHeight: 44)
                            .buttonStyle(.bordered)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "link")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tint)
                            Text(String(appLocalized: "Superset with \(partnersText)"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .lineLimit(1)
                            Spacer()
                            Button(String(appLocalized: "Split")) {
                                viewModel.splitSuperset(exerciseIndex: index)
                            }
                            .font(.caption.weight(.bold))
                            .frame(minHeight: 44)
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.10))
                )
            }

            if let variant,
                !variant.settings.isEmpty || EquipmentCatalog.offersSettings(variant.equipment)
            {
                MachineSettingsRow(settings: variant.settings) {
                    onAction(.editSettings(variant))
                }
            }

            if let variant, variant.usesPlateCalculator, let gym {
                PlateLoadButton(
                    variant: variant,
                    gym: gym,
                    weight: item.nextDisplayWeight,
                    unit: weightUnit
                ) {
                    onAction(.choosePlateSet)
                }
            } else if let variant,
                let cueWeight = item.nextDisplayWeight,
                let breakdown = variant.machineLoadBreakdown(forLoggedWeight: cueWeight)
            {
                let baseFormatted = AppFormatting.formatWeightNumber(
                    breakdown.baseWeight,
                    unit: weightUnit
                )
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(
                                AppFormatting.formatMachineLoadCue(breakdown, unit: weightUnit),
                                systemImage: "scalemass"
                            )
                            .fontWeight(.semibold)
                            Text(
                                String(
                                    appLocalized: "(base \(baseFormatted) \(weightUnit.rawValue))"
                                )
                            )
                            .foregroundStyle(.secondaryText)
                        }
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "scalemass")
                            Text(AppFormatting.formatMachineLoadCue(breakdown, unit: weightUnit))
                                .fontWeight(.semibold)
                            Text(
                                String(
                                    appLocalized: "(base \(baseFormatted) \(weightUnit.rawValue))"
                                )
                            )
                            .foregroundStyle(.secondaryText)
                        }
                    }
                }
                .font(.footnote)
                .foregroundStyle(.tint)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                )
            }

            if store.suggestsWeights {
                Text(AppFormatting.rationaleText(item.rationale))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }

            if let lighter = item.openBreakWeight {
                BreakSuggestion(
                    weeks: item.breakWeeks ?? 0,
                    lighterWeight: AppFormatting.formatWeight(
                        lighter,
                        kind: variant?.weightKind ?? .absolute,
                        unit: weightUnit
                    ),
                    currentWeight: AppFormatting.formatWeight(
                        item.workingWeight,
                        kind: variant?.weightKind ?? .absolute,
                        unit: weightUnit
                    ),
                    onApply: {
                        viewModel.applyStagnationReset(exerciseIndex: index, store: store)
                    },
                    onKeep: { viewModel.dismissStagnation(exerciseIndex: index) }
                )
            } else if let reset = resetText(kind: variant?.weightKind ?? .absolute),
                !item.stagnationHandled
            {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(reset.explanation)
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(AppTheme.warningText(for: colorScheme))
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) {
                            stagnationButtons(action: reset.action)
                        }
                    } else {
                        HStack(spacing: 8) {
                            stagnationButtons(action: reset.action)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.warningBackground(for: colorScheme))
                )
            }

            if let reduced = item.reductionWeight {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text(
                        String(
                            appLocalized:
                                "Below \(item.repRange.min) reps — next sets adjusted to \(AppFormatting.formatWeight(reduced, kind: variant?.weightKind ?? .absolute, unit: weightUnit))."
                        )
                    )
                    .font(.footnote.weight(.medium))
                }
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.warningBackground(for: colorScheme))
                )
            }
        }
        .solidCardStyle()
        // Buttons in the card keep their own action. VoiceOver opens the details with the name.
        .contentShape(Rectangle())
        .onTapGesture { onAction(.showDetails) }
    }

    private var canLinkSuperset: Bool {
        item.supersetGroup == nil && viewModel.exercises.count >= 2
    }

    private var actionsMenu: some View {
        Menu {
            Button {
                onAction(.showDetails)
            } label: {
                Label(String(appLocalized: "Details"), systemImage: "info.circle")
            }
            if canLinkSuperset {
                Button {
                    onAction(.linkSuperset)
                } label: {
                    Label(String(appLocalized: "Superset"), systemImage: "link")
                }
            }
            Divider()
            Button {
                viewModel.toggleSkip(exerciseIndex: index)
            } label: {
                Label(
                    item.isSkipped ? String(appLocalized: "Restore") : String(appLocalized: "Skip"),
                    systemImage: item.isSkipped ? "arrow.uturn.backward" : "forward.end"
                )
            }
            Button {
                onAction(.substitute)
            } label: {
                Label(String(appLocalized: "Swap"), systemImage: "arrow.triangle.2.circlepath")
            }
            Button(role: .destructive) {
                onAction(.remove)
            } label: {
                Label(String(appLocalized: "Remove exercise"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(String(appLocalized: "Exercise actions"))
    }

    /// Name with variant and target below.
    private func titleButton(exercise: Exercise?, variant: Variant?) -> some View {
        Button {
            onAction(.showDetails)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                let name = exercise?.name ?? String(appLocalized: "Exercise")
                // Shows that a tap opens something, like the rows of a list. It is part of the
                // text to follow the last word of a long name.
                let arrow = Text(Image(systemName: "chevron.right"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                Text("\(Text(verbatim: name))\u{00A0}\(arrow)")
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                    .accessibilityLabel(name)
                Group {
                    if let variant {
                        Text(
                            String(
                                appLocalized:
                                    "\(AppFormatting.variantName(variant)) · \(AppFormatting.formatRepRange(item.repRange)) reps"
                            )
                        )
                    } else {
                        Text(String(appLocalized: "No equipment chosen"))
                    }
                }
                .foregroundStyle(.secondaryText)
                .font(.subheadline)
                .frame(minHeight: 30)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(appLocalized: "Opens exercise and machine details"))
    }

    /// Names the repetitions of a reset at the same weight, otherwise the lower weight.
    private func resetText(kind: WeightKind) -> (action: String, explanation: String)? {
        if let resetReps = item.stagnationResetReps {
            let list = resetReps.map(String.init).joined(separator: ", ")
            let reps = String(appLocalized: "\(list) reps")
            let explanation = String(
                appLocalized:
                    "Reset to \(reps) at the same weight is optional."
            )
            return (String(appLocalized: "Reset to \(reps)"), explanation)
        }
        guard let resetWeight = item.stagnationResetWeight else { return nil }
        let weight = AppFormatting.formatWeight(resetWeight, kind: kind, unit: weightUnit)
        let explanation = String(
            appLocalized: "Reset to \(weight) is optional."
        )
        return (String(appLocalized: "Reset to \(weight)"), explanation)
    }

    @ViewBuilder
    private func stagnationButtons(action: String) -> some View {
        Button {
            viewModel.applyStagnationReset(exerciseIndex: index, store: store)
        } label: {
            Text(action)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)

        Button {
            viewModel.dismissStagnation(exerciseIndex: index)
        } label: {
            Text(String(appLocalized: "Keep current"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }
}
