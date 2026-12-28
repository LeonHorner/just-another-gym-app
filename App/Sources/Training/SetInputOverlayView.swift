import GymCore
import SwiftUI

/// Slide-up numeric & stepper input overlay for editing a set's weight, reps, or optional RIR.
/// Shows **Confirm & check off** ONLY when editing the next unlogged set; otherwise shows only **Done**.
struct SetInputOverlayView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Bindable var viewModel: ActiveWorkoutViewModel
    let exerciseIndex: Int
    let setIndex: Int
    let initialField: SetInputContext.Field
    let onCheckedOff: () -> Void

    @State private var activeField: SetInputContext.Field = .weight
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var rirText = ""
    @State private var showCaret = true
    @State private var problem: SetInputProblem?
    @State private var isConfirmingWeight = false
    @State private var confirmsCheckOff = false
    /// The shown value counts as selected until a key is tapped, so typing replaces it.
    @State private var replacesOnNextKey = true
    @State private var didLoad = false
    @State private var contentHeight: CGFloat = 510

    private var row: ActiveSetRow? {
        guard viewModel.exercises.indices.contains(exerciseIndex),
            viewModel.exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return nil }
        return viewModel.exercises[exerciseIndex].sets[setIndex]
    }

    private var quickReps: [Int] {
        guard let row else { return [] }
        return SetInputRules.quickReps(
            for: row.type,
            in: viewModel.exercises[exerciseIndex].repRange
        )
    }

    private var variant: Variant? {
        guard viewModel.exercises.indices.contains(exerciseIndex),
            let vid = viewModel.exercises[exerciseIndex].variantId
        else { return nil }
        return store.snapshot.variants.first { $0.id == vid }
    }

    /// Unit of the gym of this workout. The overlay works with numbers in it and converts them for saving.
    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: viewModel.gymId)
    }

    private var shownVariant: Variant? {
        variant?.expressed(in: weightUnit)
    }

    /// Plates for the entered weight, or nil without the plate calculator or a plate set.
    private var plateBreakdown: PlateBreakdown? {
        guard let variant,
            let gym = store.snapshot.gyms.first(where: { $0.id == viewModel.gymId }),
            let plateSet = gym.plateSet(forVariant: variant.id)
        else { return nil }
        return variant.plateBreakdown(forLoggedWeight: enteredWeight, plateSet: plateSet)
    }

    private var isNextUnloggedSet: Bool {
        guard let row, !row.isCompleted else { return false }
        return viewModel.nextUnloggedSetIndex(for: exerciseIndex) == setIndex
    }

    private var stepAmount: Double {
        shownVariant?.weightStep ?? weightUnit.step(fromKilograms: 2.5)
    }

    /// Moves the entered number by weight steps, or along the fixed weights of the variant.
    private func weight(movedBy steps: Int) -> Double {
        var value = AppFormatting.parseDecimalInput(weightText) ?? 0
        for _ in 0..<abs(steps) {
            // `.absolute` because the buttons change the entered number, also for assisted weights.
            let next =
                steps > 0
                ? WeightMath.nextLoadWeight(
                    from: value,
                    kind: .absolute,
                    step: stepAmount,
                    availableWeights: shownVariant?.availableWeights
                )
                : WeightMath.previousLoadWeight(
                    from: value,
                    kind: .absolute,
                    step: stepAmount,
                    availableWeights: shownVariant?.availableWeights
                )
            value = next ?? value
        }
        return value
    }

    /// Fixed weights are named directly because the distance between them can vary.
    private func weightChipLabel(steps: Int) -> String {
        if shownVariant?.availableWeights != nil {
            return AppFormatting.formatNumber(weight(movedBy: steps))
        }
        let delta = AppFormatting.formatNumber(Double(steps) * stepAmount)
        return steps > 0 ? "+\(delta)" : delta
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Header: Set badge + field switcher + delete
                HStack(spacing: 8) {
                    Text(setBadgeLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(
                            row?.type == .warmUp
                                ? AppTheme.warningText(for: colorScheme) : Color.accentColor
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    (row?.type == .warmUp ? Color.orange : Color.accentColor)
                                        .opacity(0.14)
                                )
                        )

                    Picker(String(appLocalized: "Field"), selection: $activeField) {
                        if variant?.weightKind != .bodyweight {
                            Text(weightUnit.rawValue.uppercased()).tag(SetInputContext.Field.weight)
                        }
                        Text(String(appLocalized: "REPS")).tag(SetInputContext.Field.reps)
                        if store.workoutColumn != .none {
                            Text(String(appLocalized: "RIR")).tag(SetInputContext.Field.rir)
                        }
                    }
                    .pickerStyle(.segmented)

                    Button(role: .destructive) {
                        viewModel.deleteSet(
                            exerciseIndex: exerciseIndex,
                            setIndex: setIndex,
                            store: store
                        )
                        dismiss()
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(String(appLocalized: "Delete set"))
                }

                // Live display with blinking caret + unit context + steppers
                HStack(spacing: 12) {
                    Button {
                        adjustValue(by: -1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.title3.bold())
                            .frame(width: 52, height: 56)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .accessibilityLabel(String(appLocalized: "Decrease"))

                    VStack(spacing: 2) {
                        HStack(spacing: 2) {
                            if let prefix = weightSignPrefix {
                                Text(prefix)
                                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                    .foregroundStyle(.secondaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            Text(currentFieldText.isEmpty ? "—" : currentFieldText)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(
                                    currentFieldText.isEmpty
                                        ? AnyShapeStyle(.secondaryText) : AnyShapeStyle(.primary)
                                )
                                .padding(.horizontal, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.accentColor.opacity(isValueSelected ? 0.22 : 0))
                                )
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(width: 2.5, height: 28)
                                .opacity(isValueSelected ? 0 : (showCaret ? 1 : 0.15))
                        }
                        Text(liveDisplayCaption)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(liveDisplayCaption)
                    .accessibilityValue(
                        currentFieldText.isEmpty
                            ? String(appLocalized: "Empty")
                            : (weightSignPrefix ?? "") + currentFieldText
                    )

                    Button {
                        adjustValue(by: 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.title3.bold())
                            .frame(width: 52, height: 56)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .accessibilityLabel(String(appLocalized: "Increase"))
                }

                if activeField == .weight, let variant, let plateBreakdown {
                    PlateBreakdownView(
                        breakdown: plateBreakdown,
                        kind: variant.weightKind,
                        unit: weightUnit
                    )
                } else if activeField == .weight,
                    let breakdown = variant?.machineLoadBreakdown(forLoggedWeight: enteredWeight)
                {
                    Label(
                        AppFormatting.formatMachineLoadCue(breakdown, unit: weightUnit),
                        systemImage: "scalemass"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }

                if let totalLoadText {
                    Text(totalLoadText)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }

                // Quick-pick / reset-to-suggestion pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let row, row.suggestedWeight != nil || row.suggestedReps != nil {
                            Button {
                                if let sw = row.suggestedWeight {
                                    weightText = AppFormatting.formatWeightNumber(
                                        sw,
                                        unit: weightUnit
                                    )
                                }
                                if let sr = row.suggestedReps {
                                    repsText = String(sr)
                                }
                                replacesOnNextKey = true
                                problem = nil
                            } label: {
                                Text(String(appLocalized: "Reset to suggestion")).frame(
                                    minHeight: 32
                                )
                            }
                            .buttonStyle(.bordered)
                        }

                        if activeField == .reps {
                            ForEach(quickReps, id: \.self) { preset in
                                quickPick("\(preset)", value: "\(preset)")
                            }
                        } else if activeField == .weight {
                            ForEach([-2, -1, 1, 2], id: \.self) { steps in
                                quickPick(
                                    weightChipLabel(steps: steps),
                                    value: AppFormatting.formatNumber(weight(movedBy: steps))
                                )
                            }
                        }
                    }
                }

                if let problem {
                    Text(
                        problem == .missingWeight
                            ? String(appLocalized: "Enter a weight. 0 is fine too.")
                            : String(appLocalized: "Enter at least 1 rep to check off this set.")
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
                }

                // Numeric keypad
                numericKeypad

                // Action buttons (Confirm & check off only for next unlogged set)
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 8) {
                        overlayActionButtons
                    }
                } else {
                    HStack(spacing: 12) {
                        overlayActionButtons
                    }
                }
            }
            .padding(16)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                contentHeight = $0
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // As high as the content: `.medium` hides the confirm button on small iPhones.
        .presentationDetents(
            dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(contentHeight), .large]
        )
        .presentationBackground(Color(.systemBackground))
        .presentationBackgroundInteraction(.enabled)
        .onChange(of: activeField) { _, _ in
            replacesOnNextKey = true
        }
        .alert(unusualWeightTitle, isPresented: $isConfirmingWeight) {
            Button(String(appLocalized: "Save")) { commit(confirmCheckOff: confirmsCheckOff) }
            Button(String(appLocalized: "Correct it"), role: .cancel) {
                activeField = .weight
                replacesOnNextKey = true
            }
        } message: {
            Text(String(appLocalized: "This is much more than usual. Is it a typo?"))
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            activeField =
                (variant?.weightKind == .bodyweight && initialField == .weight)
                ? .reps : initialField
            if let row {
                weightText =
                    row.weight.map { AppFormatting.formatWeightNumber($0, unit: weightUnit) } ?? ""
                repsText = row.reps.map(String.init) ?? ""
                rirText = row.rir.map(String.init) ?? ""
            }
        }
        .task(id: reduceMotion) {
            guard !reduceMotion else {
                showCaret = true
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(550))
                showCaret.toggle()
            }
        }
    }

    @ViewBuilder
    private var overlayActionButtons: some View {
        Button {
            save(confirmCheckOff: false)
        } label: {
            Text(String(appLocalized: "Done"))
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.bordered)

        if isNextUnloggedSet {
            Button {
                save(confirmCheckOff: true)
            } label: {
                Text(String(appLocalized: "Confirm & check off"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func quickPick(_ label: String, value: String) -> some View {
        Button {
            setCurrentFieldText(value)
            replacesOnNextKey = true
        } label: {
            Text(label).frame(minWidth: 28, minHeight: 32)
        }
        .buttonStyle(.bordered)
    }

    private var isValueSelected: Bool {
        replacesOnNextKey && !currentFieldText.isEmpty
    }

    /// The entered weight in kilograms.
    private var enteredWeight: Double? {
        guard variant?.weightKind != .bodyweight,
            let value = AppFormatting.parseDecimalInput(weightText)
        else { return nil }
        return variant?.kilograms(fromValue: value, in: weightUnit, replacing: row?.weight)
            ?? weightUnit.kilograms(fromValue: value, replacing: row?.weight)
    }

    /// Load including the latest body weight, or nil when none was logged or it does not matter here.
    private var totalLoadText: String? {
        guard tracksBodyWeight, activeField != .rir, let kind = variant?.weightKind,
            let bodyWeight = BodyWeightLog.latest(in: store.snapshot.bodyWeights)?.weight,
            let total = BodyWeightLog.totalLoad(
                kind: kind,
                loggedWeight: enteredWeight,
                bodyWeight: bodyWeight
            )
        else { return nil }
        let load = AppFormatting.formatTotalLoad(total, unit: weightUnit)
        return kind == .bodyweight
            ? String(appLocalized: "Body weight: \(load)")
            : String(appLocalized: "With body weight: \(load)")
    }

    private var unusualWeightTitle: String {
        let weight = AppFormatting.formatWeight(
            enteredWeight ?? 0,
            kind: variant?.weightKind ?? .absolute,
            unit: weightUnit
        )
        return String(appLocalized: "Save \(weight)?")
    }

    private var currentFieldText: String {
        switch activeField {
        case .weight: return weightText
        case .reps: return repsText
        case .rir: return rirText
        }
    }

    private var setBadgeLabel: String {
        guard let row, viewModel.exercises.indices.contains(exerciseIndex) else {
            return String(appLocalized: "Set")
        }
        if row.type == .warmUp {
            return String(appLocalized: "Warm-up")
        }
        let workingOrdinal = viewModel.exercises[exerciseIndex].sets[...setIndex]
            .filter { $0.type == .working }.count
        return String(appLocalized: "Set \(workingOrdinal)")
    }

    private var liveDisplayCaption: String {
        switch activeField {
        case .weight:
            if shownVariant?.availableWeights != nil {
                return "\(weightUnit.rawValue) · \(String(appLocalized: "Fixed weights"))"
            }
            let stepText = AppFormatting.formatNumber(stepAmount)
            return String(appLocalized: "\(weightUnit.rawValue) · Step \(stepText)")
        case .reps:
            if let target = row?.suggestedReps {
                return String(appLocalized: "Reps · Target \(target)")
            }
            return String(appLocalized: "Reps")
        case .rir:
            return String(appLocalized: "RIR (Reps in Reserve)")
        }
    }

    private var weightSignPrefix: String? {
        guard activeField == .weight, let kind = variant?.weightKind else { return nil }
        switch kind {
        case .assisted: return "−"
        case .added: return "+"
        case .absolute, .bodyweight: return nil
        }
    }

    private func setCurrentFieldText(_ value: String) {
        switch activeField {
        case .weight: weightText = value
        case .reps: repsText = value
        case .rir: rirText = value
        }
        problem = nil
    }

    private var numericKeypad: some View {
        let dec = AppFormatting.decimalSeparator()
        let rows: [[String]] = [
            ["1", "2", "3"],
            ["4", "5", "6"],
            ["7", "8", "9"],
            [activeField == .weight ? dec : "", "0", SetInputRules.deleteKey],
        ]
        return VStack(spacing: 6) {
            ForEach(rows, id: \.self) { rowItems in
                HStack(spacing: 8) {
                    ForEach(rowItems, id: \.self) { key in
                        if key.isEmpty {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 44)
                        } else {
                            Button {
                                handleKey(key)
                            } label: {
                                Text(key)
                                    .font(.title3.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10).fill(
                                            Color(.secondarySystemBackground)
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(
                                key == SetInputRules.deleteKey
                                    ? String(appLocalized: "Delete digit") : key
                            )
                        }
                    }
                }
            }
        }
    }

    private func handleKey(_ key: String) {
        let maxDigits: Int
        switch activeField {
        case .weight: maxDigits = 4
        case .reps: maxDigits = 3
        case .rir: maxDigits = 1
        }
        setCurrentFieldText(
            SetInputRules.text(
                after: key,
                in: currentFieldText,
                replaces: replacesOnNextKey,
                maxDigits: maxDigits,
                decimalSeparator: AppFormatting.decimalSeparator()
            )
        )
        replacesOnNextKey = false
    }

    private func adjustValue(by direction: Int) {
        replacesOnNextKey = true
        problem = nil
        switch activeField {
        case .weight:
            weightText = AppFormatting.formatNumber(weight(movedBy: direction))
        case .reps:
            let current = Int(repsText) ?? 0
            let next = max(0, current + direction)
            repsText = "\(next)"
        case .rir:
            let current = Int(rirText) ?? 0
            let next = min(10, max(0, current + direction))
            rirText = "\(next)"
        }
    }

    private func save(confirmCheckOff: Bool) {
        // Values of a later set may stay incomplete, those of a logged one may not.
        if confirmCheckOff || row?.isCompleted == true {
            problem = SetInputRules.problem(
                weight: enteredWeight,
                reps: Int(repsText),
                kind: variant?.weightKind ?? .absolute
            )
            if let problem {
                activeField = problem == .missingWeight ? .weight : .reps
                return
            }
        }
        let reference = viewModel.referenceWeight(exerciseIndex: exerciseIndex, setIndex: setIndex)
        if let enteredWeight, WeightMath.isUnusuallyHigh(enteredWeight, comparedTo: reference) {
            confirmsCheckOff = confirmCheckOff
            isConfirmingWeight = true
            return
        }
        commit(confirmCheckOff: confirmCheckOff)
    }

    private func commit(confirmCheckOff: Bool) {
        viewModel.updateSet(
            exerciseIndex: exerciseIndex,
            setIndex: setIndex,
            weight: enteredWeight,
            reps: Int(repsText),
            rir: store.workoutColumn != .none ? Int(rirText) : nil,
            confirmCheckOff: confirmCheckOff,
            store: store
        )
        if confirmCheckOff {
            onCheckedOff()
        }
        dismiss()
    }
}
