import GymCore
import SwiftUI

/// Where the values of the previous session appear in the set table, from the widest to the narrowest layout.
enum SetTableLayout: CaseIterable {
    /// Own column next to the inputs.
    case previousInColumn
    /// Second line below the inputs when the column would be cut off.
    case previousBelow
    /// Every input on its own line, for large text.
    case stacked
}

/// Widths of the columns with values, shared by the header and the rows.
struct SetTableColumnWidths {
    let weight: CGFloat
    let reps: CGFloat
    let rir: CGFloat
    let tenRM: CGFloat
    let spacing: CGFloat
}

/// Solid table with the sets of an exercise and the buttons to add and remove sets.
struct SetTableCard: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: ActiveWorkoutViewModel
    let item: ActiveExerciseItem
    let exerciseIndex: Int
    let weightUnit: WeightUnit
    let onEdit: (_ setIndex: Int, _ field: SetInputContext.Field) -> Void
    let onCheckOff: (_ setIndex: Int) -> Void
    let onEditRest: () -> Void

    /// Column widths of the set table, growing with Dynamic Type so header and cells stay aligned.
    @ScaledMetric(relativeTo: .body) private var weightColumnWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var repsColumnWidth: CGFloat = 56
    @ScaledMetric(relativeTo: .body) private var rirColumnWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var tenRMColumnWidth: CGFloat = 54

    private var columnWidths: SetTableColumnWidths {
        // The 10RM is wider than the RIR, so the inputs step back to leave room for the previous values.
        let showsTenRM = store.workoutColumn == .tenRM
        return SetTableColumnWidths(
            weight: weightColumnWidth * (showsTenRM ? 0.85 : 1),
            reps: repsColumnWidth * (showsTenRM ? 0.8 : 1),
            rir: rirColumnWidth,
            tenRM: tenRMColumnWidth,
            spacing: showsTenRM ? 4 : 6
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    addWarmUpButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
            } else {
                HStack {
                    title
                    Spacer()
                    addWarmUpButton
                }
                .padding(.horizontal, 6)
            }

            if dynamicTypeSize.isAccessibilitySize {
                rows(layout: .stacked)
            } else {
                // One layout for the whole table: the first one that shows every value in full.
                ViewThatFits(in: .horizontal) {
                    ForEach(SetTableLayout.allCases, id: \.self) { layout in
                        VStack(spacing: 8) {
                            if layout != .stacked {
                                header(layout: layout)
                            }
                            rows(layout: layout)
                        }
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    addSetButton
                    Spacer(minLength: 8)
                    restButton
                    Spacer(minLength: 8)
                    removeSetButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        addSetButton
                        Spacer(minLength: 8)
                        removeSetButton
                    }
                    restButton
                }
            }
            // The same as in a set row, so that the frame lines up with the set numbers.
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .solidCardStyle()
    }

    private func header(layout: SetTableLayout) -> some View {
        HStack(spacing: columnWidths.spacing) {
            Text(String(appLocalized: "SET"))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 36, alignment: .center)
            if layout == .previousInColumn {
                Text(String(appLocalized: "PREV"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            Text(weightUnit.rawValue.uppercased())
                .frame(width: columnWidths.weight, alignment: .center)
            Text(String(appLocalized: "REPS"))
                .frame(width: columnWidths.reps, alignment: .center)
            switch store.workoutColumn {
            case .none:
                EmptyView()
            case .rir:
                Text(String(appLocalized: "RIR"))
                    .frame(width: columnWidths.rir, alignment: .center)
            case .tenRM:
                Text(String(appLocalized: "10RM"))
                    .frame(width: columnWidths.tenRM, alignment: .center)
            }
            Color.clear
                .frame(width: 44, height: 0)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondaryText)
        .padding(.horizontal, 6)
    }

    private func rows(layout: SetTableLayout) -> some View {
        let variant = store.snapshot.variants.first { $0.id == item.variantId }
        let nextIndex = item.nextUnloggedSetIndex
        return ForEach(Array(item.sets.enumerated()), id: \.element.id) { setIndex, row in
            SetTableRow(
                viewModel: viewModel,
                item: item,
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                row: row,
                kind: variant?.weightKind ?? .absolute,
                weightUnit: weightUnit,
                isNext: nextIndex == setIndex,
                layout: layout,
                columnWidths: columnWidths,
                onEdit: { onEdit(setIndex, $0) },
                onCheckOff: { onCheckOff(setIndex) }
            )
        }
    }

    private var title: some View {
        Text(String(appLocalized: "Sets"))
            .font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    /// Stands above the sets, because a warm-up is added before them.
    private var addWarmUpButton: some View {
        Button {
            viewModel.addWarmUpSet(exerciseIndex: exerciseIndex, store: store)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                Text(String(appLocalized: "Warm-up"))
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(appLocalized: "Add warm-up set"))
    }

    /// Looks like the next row of the table, where the new set appears.
    private var addSetButton: some View {
        Button {
            viewModel.addWorkingSet(exerciseIndex: exerciseIndex, store: store)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .frame(minWidth: 34, minHeight: 34)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                Color.accentColor.opacity(0.5),
                                style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
                            )
                    )
                    .frame(minWidth: 36)
                Text(String(appLocalized: "Set"))
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(appLocalized: "Add set"))
    }

    private var restButton: some View {
        ExerciseRestButton(seconds: item.restSeconds, action: onEditRest)
            .lineLimit(1)
    }

    /// Takes away the last open working set. Logged sets are only deleted one by one.
    private var removeSetButton: some View {
        let isEnabled = item.lastOpenWorkingSetIndex != nil
        return Button {
            viewModel.deleteLastOpenWorkingSet(exerciseIndex: exerciseIndex, store: store)
        } label: {
            Image(systemName: "trash")
                .font(.body)
                .foregroundStyle(isEnabled ? Color.secondaryText : Color(.quaternaryLabel))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .accessibilityLabel(String(appLocalized: "Delete last open set"))
    }
}
