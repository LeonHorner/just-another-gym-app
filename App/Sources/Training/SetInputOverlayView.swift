import GymCore
import SwiftUI

/// Slide-up numeric & stepper input overlay for editing a set's weight, reps, or optional RIR.
/// Shows **Confirm & check off** ONLY when editing the next unlogged set; otherwise shows only **Done**.
struct SetInputOverlayView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
    @State private var zeroRepWarning = false
    @State private var didLoad = false

    private var row: ActiveSetRow? {
        guard viewModel.exercises.indices.contains(exerciseIndex),
            viewModel.exercises[exerciseIndex].sets.indices.contains(setIndex)
        else { return nil }
        return viewModel.exercises[exerciseIndex].sets[setIndex]
    }

    private var variant: Variant? {
        guard viewModel.exercises.indices.contains(exerciseIndex),
            let vid = viewModel.exercises[exerciseIndex].variantId
        else { return nil }
        return store.snapshot.variants.first { $0.id == vid }
    }

    private var isNextUnloggedSet: Bool {
        guard let row, !row.isCompleted else { return false }
        return viewModel.nextUnloggedSetIndex(for: exerciseIndex) == setIndex
    }

    private var stepAmount: Double {
        variant?.weightStep ?? 2.5
    }

    /// Moves the entered number by weight steps, or along the fixed weights of the variant.
    private func weight(movedBy steps: Int) -> Double {
        var value = AppFormatting.parseDecimalInput(weightText) ?? 0
        for _ in 0..<abs(steps) {
            // `.absolute` because the buttons change the entered number, also for assisted weights.
            let next =
                steps > 0
                ? WeightMath.nextLoadWeight(
                    from: value, kind: .absolute, step: stepAmount, availableWeights: variant?.availableWeights
                )
                : WeightMath.previousLoadWeight(
                    from: value, kind: .absolute, step: stepAmount, availableWeights: variant?.availableWeights
                )
            value = next ?? value
        }
        return value
    }

    /// Fixed weights are named directly because the distance between them can vary.
    private func weightChipLabel(steps: Int) -> String {
        if variant?.availableWeights != nil {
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
                        .foregroundStyle(row?.type == .warmUp ? Color.orange : Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill((row?.type == .warmUp ? Color.orange : Color.accentColor).opacity(0.14))
                        )

                    Picker(String(localized: "Field"), selection: $activeField) {
                        if variant?.weightKind != .bodyweight {
                            Text(store.weightUnit.rawValue.uppercased()).tag(SetInputContext.Field.weight)
                        }
                        Text(String(localized: "REPS")).tag(SetInputContext.Field.reps)
                        if store.showRIRColumn {
                            Text(String(localized: "RIR")).tag(SetInputContext.Field.rir)
                        }
                    }
                    .pickerStyle(.segmented)

                    Button(role: .destructive) {
                        viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
                        dismiss()
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(String(localized: "Delete set"))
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
                    .accessibilityLabel(String(localized: "Decrease"))

                    VStack(spacing: 2) {
                        HStack(spacing: 2) {
                            if let prefix = weightSignPrefix {
                                Text(prefix)
                                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            Text(currentFieldText.isEmpty ? "0" : currentFieldText)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(width: 2.5, height: 28)
                                .opacity(showCaret ? 1 : 0.15)
                        }
                        Text(liveDisplayCaption)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))

                    Button {
                        adjustValue(by: 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.title3.bold())
                            .frame(width: 52, height: 56)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .accessibilityLabel(String(localized: "Increase"))
                }

                if activeField == .weight,
                    let breakdown = variant?.machineLoadBreakdown(forLoggedWeight: AppFormatting.parseDecimalInput(weightText))
                {
                    Label(
                        AppFormatting.formatMachineLoadCue(breakdown, unit: store.weightUnit),
                        systemImage: "scalemass"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }

                // Quick-pick / reset-to-suggestion pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let row, row.suggestedWeight != nil || row.suggestedReps != nil {
                            Button(String(localized: "Reset to suggestion")) {
                                if let sw = row.suggestedWeight {
                                    weightText = AppFormatting.formatNumber(sw)
                                }
                                if let sr = row.suggestedReps {
                                    repsText = String(sr)
                                }
                                zeroRepWarning = false
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if activeField == .reps {
                            ForEach([6, 8, 10, 12, 15], id: \.self) { preset in
                                Button("\(preset)") {
                                    repsText = "\(preset)"
                                    zeroRepWarning = false
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        } else if activeField == .weight {
                            ForEach([-2, -1, 1, 2], id: \.self) { steps in
                                Button(weightChipLabel(steps: steps)) {
                                    weightText = AppFormatting.formatNumber(weight(movedBy: steps))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }

                if zeroRepWarning {
                    Text(String(localized: "Enter at least 1 rep to check off this set."))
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
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(490), .medium, .large])
        .presentationBackground(Color(.systemBackground))
        .presentationBackgroundInteraction(.enabled)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            activeField = (variant?.weightKind == .bodyweight && initialField == .weight) ? .reps : initialField
            if let row {
                weightText = row.weight.map(AppFormatting.formatNumber) ?? ""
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
            Text(String(localized: "Done"))
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.bordered)

        if isNextUnloggedSet {
            Button {
                save(confirmCheckOff: true)
            } label: {
                Text(String(localized: "Confirm & check off"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
        }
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
            return String(localized: "Set")
        }
        if row.type == .warmUp {
            return String(localized: "Warm-up")
        }
        let workingOrdinal = viewModel.exercises[exerciseIndex].sets[...setIndex]
            .filter { $0.type == .working }.count
        return String(localized: "Set \(workingOrdinal)")
    }

    private var liveDisplayCaption: String {
        switch activeField {
        case .weight:
            if variant?.availableWeights != nil {
                return "\(store.weightUnit.rawValue) · \(String(localized: "Fixed weights"))"
            }
            let stepText = AppFormatting.formatNumber(stepAmount)
            return String(localized: "\(store.weightUnit.rawValue) · Step \(stepText)")
        case .reps:
            if let target = row?.suggestedReps {
                return String(localized: "Reps · Target \(target)")
            }
            return String(localized: "Reps")
        case .rir:
            return String(localized: "RIR (Reps in Reserve)")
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
        case .reps:
            repsText = value
            zeroRepWarning = false
        case .rir: rirText = value
        }
    }

    private var numericKeypad: some View {
        let dec = AppFormatting.decimalSeparator()
        let rows: [[String]] = [
            ["1", "2", "3"],
            ["4", "5", "6"],
            ["7", "8", "9"],
            [activeField == .weight ? dec : "", "0", "⌫"],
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
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func handleKey(_ key: String) {
        var text = currentFieldText
        let dec = AppFormatting.decimalSeparator()
        if key == "⌫" {
            if !text.isEmpty { text.removeLast() }
        } else if key == "." || key == "," {
            if !text.contains(".") && !text.contains(",") {
                text = text.isEmpty ? "0\(dec)" : text + dec
            }
        } else {
            text = text == "0" ? key : text + key
        }
        setCurrentFieldText(text)
    }

    private func adjustValue(by direction: Int) {
        switch activeField {
        case .weight:
            weightText = AppFormatting.formatNumber(weight(movedBy: direction))
        case .reps:
            let current = Int(repsText) ?? 0
            let next = max(0, current + direction)
            repsText = "\(next)"
            zeroRepWarning = false
        case .rir:
            let current = Int(rirText) ?? 0
            let next = min(10, max(0, current + direction))
            rirText = "\(next)"
        }
    }

    private func save(confirmCheckOff: Bool) {
        let parsedWeight = variant?.weightKind == .bodyweight ? nil : AppFormatting.parseDecimalInput(weightText)
        let parsedReps = Int(repsText)
        let parsedRIR = store.showRIRColumn ? Int(rirText) : nil

        if confirmCheckOff && (parsedReps ?? 0) <= 0 {
            zeroRepWarning = true
            activeField = .reps
            return
        }

        viewModel.updateSet(
            exerciseIndex: exerciseIndex,
            setIndex: setIndex,
            weight: parsedWeight,
            reps: parsedReps,
            rir: parsedRIR,
            confirmCheckOff: confirmCheckOff,
            store: store
        )
        if confirmCheckOff {
            onCheckedOff()
        }
        dismiss()
    }
}
