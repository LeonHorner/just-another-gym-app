import GymCore
import SwiftUI

/// One set in the table of a running workout: number, previous values, inputs and the button to check it off.
struct SetTableRow: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let viewModel: ActiveWorkoutViewModel
    let item: ActiveExerciseItem
    let exerciseIndex: Int
    let setIndex: Int
    let row: ActiveSetRow
    let kind: WeightKind
    let weightUnit: WeightUnit
    /// Whether this is the next open set.
    let isNext: Bool
    let layout: SetTableLayout
    let columnWidths: SetTableColumnWidths
    let onEdit: (SetInputContext.Field) -> Void
    let onCheckOff: () -> Void

    var body: some View {
        Group {
            if layout == .stacked {
                stackedCells
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    compactCells
                    if layout == .previousBelow && row.type == .working {
                        Text("\(String(appLocalized: "PREV")): \(previousText)")
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                            .padding(.leading, 6)
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, layout == .stacked ? 8 : 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isNext ? Color.accentColor.opacity(0.10) : .clear)
        )
        .contextMenu {
            Button(role: .destructive) {
                viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
            } label: {
                Label(String(appLocalized: "Delete set"), systemImage: "trash")
            }
        }
    }

    // MARK: - Texts and colors

    private var workingOrdinal: Int? {
        item.sets.workingOrdinal(at: setIndex)
    }

    private var setLabel: String {
        row.type == .warmUp ? "W" : String(workingOrdinal ?? (setIndex + 1))
    }

    private var setName: String {
        row.type == .warmUp
            ? String(appLocalized: "Warm-up")
            : String(appLocalized: "Set \(workingOrdinal ?? setIndex + 1)")
    }

    private var setBadgeFG: Color {
        if row.type == .warmUp { return AppTheme.warningText(for: colorScheme) }
        if row.isCompleted { return AppTheme.completedAccentText(for: colorScheme) }
        if isNext { return Color.accentColor }
        return .secondaryText
    }

    private var setBadgeBG: Color {
        if row.type == .warmUp { return Color.orange.opacity(0.16) }
        if row.isCompleted {
            return AppTheme.completedAccentText(for: colorScheme).opacity(0.16)
        }
        if isNext { return Color.accentColor.opacity(0.14) }
        return Color(.tertiarySystemFill)
    }

    private var weightText: String {
        AppFormatting.formatSignedWeightCell(row.weight, kind: kind, unit: weightUnit)
    }

    private var repsText: String { row.reps.map(String.init) ?? "—" }

    private var rirText: String { row.rir.map(String.init) ?? "—" }

    /// The same set of the previous session.
    private var previousSet: WorkoutSet? {
        guard let ordinal = workingOrdinal, ordinal - 1 < item.previousSets.count else {
            return nil
        }
        return item.previousSets[ordinal - 1]
    }

    private var previousText: String {
        previousSet.map { AppFormatting.formatSetCompact($0, unit: weightUnit, kind: kind) } ?? "—"
    }

    private var shownSet: WorkoutSet {
        WorkoutSet(type: row.type, weight: row.weight, reps: row.reps)
    }

    private var tenRMText: String {
        StatisticsEngine.estimated10RM(of: shownSet, kind: kind)
            .map { AppFormatting.formatTenRM($0, unit: weightUnit) } ?? "—"
    }

    private var comparison: SetComparison? {
        previousSet.flatMap {
            StatisticsEngine.compareSets(shownSet, previous: $0, kind: kind)
        }
    }

    private var checkOffLabel: String {
        let action =
            row.isCompleted
            ? String(appLocalized: "Uncheck set")
            : (isNext
                ? String(appLocalized: "Log set")
                : String(appLocalized: "Complete previous set first"))
        return "\(setName), \(action)"
    }

    private func accessibilityValue(_ text: String) -> String {
        text == "—" ? String(appLocalized: "Empty") : text
    }

    // MARK: - One line

    private var compactCells: some View {
        HStack(spacing: columnWidths.spacing) {
            Text(setLabel)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(setBadgeFG)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(setBadgeBG))
                .frame(width: 36, alignment: .center)

            if layout == .previousInColumn {
                Text(previousText)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }

            Button {
                onEdit(.weight)
            } label: {
                Text(weightText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 2)
                    .frame(minWidth: columnWidths.weight, minHeight: 44)
                    .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                    .background(valueBackground)
            }
            .buttonStyle(.plain)
            .disabled(kind == .bodyweight)
            .accessibilityLabel("\(setName), \(String(appLocalized: "Weight"))")
            .accessibilityValue(accessibilityValue(weightText))

            Button {
                onEdit(.reps)
            } label: {
                Text(repsText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 2)
                    .frame(minWidth: columnWidths.reps, minHeight: 44)
                    .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                    .background(valueBackground)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(setName), \(String(appLocalized: "Reps"))")
            .accessibilityValue(accessibilityValue(repsText))

            if store.workoutColumn == .tenRM {
                tenRMValue
                    .frame(minWidth: columnWidths.tenRM, minHeight: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tenRMLabel)
                    .accessibilityValue(tenRMAccessibilityValue)
            }

            if store.workoutColumn == .rir {
                Button {
                    onEdit(.rir)
                } label: {
                    Text(rirText)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .fixedSize()
                        .frame(minWidth: columnWidths.rir, minHeight: 44)
                        .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                        .background(valueBackground)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(setName), \(String(appLocalized: "RIR"))")
                .accessibilityValue(accessibilityValue(rirText))
            }

            checkOffButton
        }
    }

    // MARK: - Every input on its own line

    private var stackedCells: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(setLabel)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(setBadgeFG)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 36, minHeight: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(setBadgeBG)
                    )

                Text("\(String(appLocalized: "PREV")): \(previousText)")
                    .font(.caption)
                    .foregroundStyle(.secondaryText)

                Spacer(minLength: 8)

                checkOffButton
            }

            VStack(spacing: 6) {
                stackedInput(
                    caption: weightUnit.rawValue.uppercased(),
                    value: weightText,
                    accessibilityLabel: "\(setName), \(String(appLocalized: "Weight"))",
                    disabled: kind == .bodyweight
                ) {
                    onEdit(.weight)
                }

                stackedInput(
                    caption: String(appLocalized: "REPS"),
                    value: repsText,
                    accessibilityLabel: "\(setName), \(String(appLocalized: "Reps"))",
                    disabled: false
                ) {
                    onEdit(.reps)
                }

                if store.workoutColumn == .tenRM && row.type == .working {
                    HStack {
                        Text(String(appLocalized: "10RM"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondaryText)
                        Spacer()
                        tenRMValue
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tenRMLabel)
                    .accessibilityValue(tenRMAccessibilityValue)
                }

                if store.workoutColumn == .rir {
                    stackedInput(
                        caption: String(appLocalized: "RIR"),
                        value: rirText,
                        accessibilityLabel: "\(setName), \(String(appLocalized: "RIR"))",
                        disabled: false
                    ) {
                        onEdit(.rir)
                    }
                }
            }
        }
    }

    private func stackedInput(
        caption: String,
        value: String,
        accessibilityLabel: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                Spacer()
                Text(value)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
            .background(valueBackground)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue(value))
    }

    // MARK: - Shared parts

    private var tenRMLabel: String {
        "\(setName), \(String(appLocalized: "Estimated 10RM"))"
    }

    private var tenRMAccessibilityValue: String {
        guard let comparison else { return accessibilityValue(tenRMText) }
        let text = AppFormatting.spokenComparison(comparison, unit: weightUnit)
        return tenRMText == "—" ? text : "\(tenRMText), \(text)"
    }

    /// Calculated, so it has no background like the values that can be tapped.
    private var tenRMValue: some View {
        VStack(alignment: layout == .stacked ? .trailing : .center, spacing: 0) {
            Text(tenRMText)
                .font(.body.weight(.medium))
                .foregroundStyle(
                    row.isCompleted || row.type == .warmUp ? Color.secondaryText : Color.primary
                )
            if let comparison {
                Text(AppFormatting.formatComparison(comparison, unit: weightUnit))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(
                        comparison.result == .better
                            ? AppTheme.completedAccentText(for: colorScheme) : Color.secondaryText
                    )
            }
        }
        .monospacedDigit()
        .fixedSize()
    }

    /// The next set stands out, an open one can be filled in and a logged one steps back.
    @ViewBuilder
    private var valueBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if isNext {
            shape.fill(Color(.secondarySystemGroupedBackground))
                .overlay(shape.strokeBorder(Color.accentColor.opacity(0.3), lineWidth: 1))
        } else if !row.isCompleted {
            shape.fill(Color(.tertiarySystemFill))
        }
    }

    private var checkOffButton: some View {
        Button(action: onCheckOff) {
            checkOffBadge
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex))
        .accessibilityLabel(checkOffLabel)
        // The checkmark symbol adds the trait by itself, also to the next open set.
        .accessibilityRemoveTraits(row.isCompleted ? [] : .isSelected)
    }

    private var checkOffBadge: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Group {
            if row.isCompleted {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(shape.fill(Color.green))
            } else if isNext {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(shape.fill(Color.accentColor))
            } else {
                shape.strokeBorder(Color(.tertiaryLabel), lineWidth: 1.5)
                    .frame(width: 34, height: 34)
            }
        }
    }
}

extension [ActiveSetRow] {
    /// Number of the set at `index` among the working sets, starting at 1. Nil for a warm-up set.
    func workingOrdinal(at index: Int) -> Int? {
        guard self[index].type == .working else { return nil }
        return self[...index].filter { $0.type == .working }.count
    }
}
