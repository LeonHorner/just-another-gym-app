import GymCore
import SwiftUI

/// Editing context passed to the slide-up numeric overlay.
struct SetInputContext: Identifiable, Equatable {
    enum Field: Hashable {
        case weight
        case reps
        case rir
    }

    let id = UUID()
    let exerciseIndex: Int
    let setIndex: Int
    let initialField: Field
}

/// Guided full-screen active workout screen with Liquid Glass top chrome, individual linked
/// superset pills, solid tabular set list, sequential check-off, Rule 4 live reduction,
/// on-the-fly gym variant assignment, warm-up additions, and swipe-to-delete with undo.
struct ActiveWorkoutView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Bindable var restTimer: RestTimerController
    let onMinimize: () -> Void
    let onFinished: () -> Void
    let onDiscarded: () -> Void

    @State private var inputContext: SetInputContext?
    @State private var showDayOverview = false
    @State private var showAddExercise = false
    @State private var showFinishSheet = false
    @State private var showLinkSuperset = false
    @State private var showCreateVariant = false
    @State private var isEditingSets = false
    @State private var hapticSuccessCount = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topExerciseStrip

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let index = validCurrentIndex {
                            let item = viewModel.exercises[index]
                            exerciseHeaderCard(item: item, index: index)

                            if item.variantId == nil, let gymId = viewModel.gymId {
                                missingGymVariantCard(item: item, index: index, gymId: gymId)
                            } else {
                                setTableCard(item: item, exerciseIndex: index)
                            }
                        } else {
                            emptyWorkoutPrompt
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                }

                if let undo = viewModel.undoDeletedSet {
                    undoBanner(undo)
                }

                restTimerPill
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onMinimize()
                    } label: {
                        Image(systemName: "chevron.down")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(String(localized: "Minimize workout"))
                }

                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(viewModel.title)
                            .font(.subheadline.weight(.semibold))
                        Text(
                            "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount)"
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showDayOverview = true
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .accessibilityLabel(String(localized: "Workout overview"))

                    Button(String(localized: "Finish")) {
                        showFinishSheet = true
                    }
                    .fontWeight(.semibold)
                }
            }
            .sensoryFeedback(.success, trigger: hapticSuccessCount)
            .sensoryFeedback(.warning, trigger: restTimer.finishedAnnouncementCount)
            .onChange(of: restTimer.finishedAnnouncementCount) { _, _ in
                announce(String(localized: "Rest finished"))
            }
            .alert(
                String(localized: "Rest timer notifications"),
                isPresented: $restTimer.showNotificationExplanation
            ) {
                Button(String(localized: "Not now"), role: .cancel) {
                    restTimer.dismissNotificationExplanation()
                }
                Button(String(localized: "Allow notifications")) {
                    restTimer.confirmNotificationPermission()
                }
            } message: {
                Text(String(localized: "Get a local alert when your rest ends while the app is in the background. Everything works without notifications too."))
            }
            .sheet(item: $inputContext) { ctx in
                SetInputOverlayView(
                    viewModel: viewModel,
                    exerciseIndex: ctx.exerciseIndex,
                    setIndex: ctx.setIndex,
                    initialField: ctx.initialField,
                    onCheckedOff: {
                        hapticSuccessCount += 1
                        announce(viewModel.lastAnnouncement)
                    }
                )
            }
            .sheet(isPresented: $showDayOverview) {
                DayOverviewSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showAddExercise) {
                AddExerciseSheet { exerciseId in
                    viewModel.addExercise(exerciseId: exerciseId, store: store)
                }
            }
            .sheet(isPresented: $showLinkSuperset) {
                if let index = validCurrentIndex {
                    LinkSupersetSheet(viewModel: viewModel, sourceIndex: index)
                }
            }
            .sheet(isPresented: $showFinishSheet) {
                FinishWorkoutSheet(
                    viewModel: viewModel,
                    onSave: {
                        viewModel.saveSession(to: store)
                        onFinished()
                    },
                    onDiscard: {
                        onDiscarded()
                    }
                )
            }
            .sheet(isPresented: $showCreateVariant) {
                if let index = validCurrentIndex {
                    NavigationStack {
                        VariantEditorView(
                            exerciseId: viewModel.exercises[index].exerciseId,
                            existingVariant: nil,
                            isPresentedModally: true
                        ) { saved in
                            viewModel.assignVariant(saved, toExerciseAt: index, store: store)
                        }
                    }
                }
            }
        }
    }

    private var validCurrentIndex: Int? {
        viewModel.exercises.indices.contains(viewModel.selectedExerciseIndex)
            ? viewModel.selectedExerciseIndex
            : nil
    }

    // MARK: - Top exercise pill strip (supersets visually linked)

    private var topExerciseStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = idx == viewModel.selectedExerciseIndex
                    let prevSameGroup = idx > 0
                        && item.supersetGroup != nil
                        && viewModel.exercises[idx - 1].supersetGroup == item.supersetGroup

                    if prevSameGroup {
                        Image(systemName: "link")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }

                    Button {
                        isEditingSets = false
                        viewModel.selectedExerciseIndex = idx
                    } label: {
                        HStack(spacing: 4) {
                            Text(viewModel.pillLabel(for: idx))
                                .font(.caption.weight(.bold))
                            if allWorkingDone(item) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                        .foregroundStyle(isSelected ? .white : (item.isSkipped ? .secondary : .primary))
                        .background {
                            if isSelected {
                                Capsule().fill(Color.accentColor)
                            } else {
                                Capsule().fill(Color(.secondarySystemGroupedBackground))
                            }
                        }
                        .overlay {
                            if item.supersetGroup != nil && !isSelected {
                                Capsule().strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(pillAccessibilityLabel(index: idx, item: item))
                }

                Button {
                    showAddExercise = true
                } label: {
                    Label(String(localized: "Exercise"), systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                }
                .liquidGlassChrome(in: Capsule())
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Exercise header

    private func exerciseHeaderCard(item: ActiveExerciseItem, index: Int) -> some View {
        let exercise = store.snapshot.exercises.first { $0.id == item.exerciseId }
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise?.name ?? String(localized: "Exercise"))
                        .font(.title3.bold())
                    if let variant {
                        Text("\(variant.equipment) · \(AppFormatting.formatRepRange(item.repRange)) reps")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(String(localized: "No variant assigned for this gym"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                supersetButton(item: item, index: index)
            }

            if let settings = variant?.settings, !settings.isEmpty {
                Label(settings, systemImage: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let variant,
                let cueWeight = nextDisplayWeight(for: item, exerciseIndex: index),
                let breakdown = variant.machineLoadBreakdown(forLoggedWeight: cueWeight)
            {
                let baseFormatted = AppFormatting.formatNumber(breakdown.baseWeight)
                HStack(spacing: 6) {
                    Image(systemName: "scalemass")
                    Text(AppFormatting.formatMachineLoadCue(breakdown, unit: store.weightUnit))
                        .fontWeight(.semibold)
                    Text(String(localized: "(base \(baseFormatted) \(store.weightUnit.rawValue))"))
                        .foregroundStyle(.secondary)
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

            Text(AppFormatting.rationaleText(item.rationale))
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let reduced = item.reductionWeight {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text(
                        String(
                            localized: "Below \(item.repRange.min) reps — next sets adjusted to \(AppFormatting.formatWeight(reduced, kind: variant?.weightKind ?? .absolute, unit: store.weightUnit))."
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
    }

    @ViewBuilder
    private func supersetButton(item: ActiveExerciseItem, index: Int) -> some View {
        if item.supersetGroup != nil {
            Button {
                viewModel.splitSuperset(exerciseIndex: index)
            } label: {
                Label(String(localized: "Split"), systemImage: "link.badge.minus")
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
        } else if viewModel.exercises.count >= 2 {
            Button {
                showLinkSuperset = true
            } label: {
                Label(String(localized: "Superset"), systemImage: "link")
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - Inline missing gym variant card

    private func missingGymVariantCard(item: ActiveExerciseItem, index: Int, gymId: UUID) -> some View {
        let adoptable = VariantResolver.adoptableVariants(
            for: item.exerciseId,
            forGym: gymId,
            from: store.snapshot.variants
        )
        return VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "No machine assigned for this gym"))
                .font(.headline)
            Text(String(localized: "Pick an existing variant to share its history with this gym, or create a new one."))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ForEach(adoptable) { variant in
                Button {
                    viewModel.adoptVariant(variant, forExerciseAt: index, store: store)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "Use \(variant.equipment)"))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(String(localized: "Shares history with this gym"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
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
                showCreateVariant = true
            } label: {
                Label(String(localized: "Create new variant"), systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .solidCardStyle()
    }

    // MARK: - Solid tabular set list

    private func setTableCard(item: ActiveExerciseItem, exerciseIndex: Int) -> some View {
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }
        let kind = variant?.weightKind ?? .absolute
        let showRIR = store.showRIRColumn
        let nextIndex = viewModel.nextUnloggedSetIndex(for: exerciseIndex)

        return VStack(spacing: 8) {
            HStack {
                Text(String(localized: "Sets"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !item.sets.isEmpty {
                    Button(isEditingSets ? String(localized: "Done") : String(localized: "Edit")) {
                        isEditingSets.toggle()
                    }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 32)
                }
            }
            .padding(.horizontal, 6)

            // Column headers
            HStack(spacing: 6) {
                Text(String(localized: "SET"))
                    .frame(width: 34, alignment: .leading)
                Text(String(localized: "PREV"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(store.weightUnit.rawValue.uppercased())
                    .frame(width: 64, alignment: .center)
                Text(String(localized: "REPS"))
                    .frame(width: 56, alignment: .center)
                if showRIR {
                    Text(String(localized: "RIR"))
                        .frame(width: 40, alignment: .center)
                }
                Image(systemName: isEditingSets ? "trash" : "checkmark")
                    .frame(width: 44, alignment: .center)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)

            ForEach(Array(item.sets.enumerated()), id: \.element.id) { setIdx, row in
                setRowView(
                    item: item,
                    exerciseIndex: exerciseIndex,
                    setIndex: setIdx,
                    row: row,
                    kind: kind,
                    showRIR: showRIR,
                    isNext: nextIndex == setIdx
                )
            }

            HStack(spacing: 10) {
                Button {
                    viewModel.addWarmUpSet(exerciseIndex: exerciseIndex, store: store)
                } label: {
                    Label(String(localized: "Warm-up"), systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)

                Button {
                    viewModel.addWorkingSet(exerciseIndex: exerciseIndex)
                } label: {
                    Label(String(localized: "Set"), systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 6)
        }
        .solidCardStyle()
    }

    private func setRowView(
        item: ActiveExerciseItem,
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        showRIR: Bool,
        isNext: Bool
    ) -> some View {
        let canCheck = viewModel.canCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex)
        let workingOrdinal = workingSetOrdinal(in: item.sets, at: setIndex)
        let setLabel: String = row.type == .warmUp ? "W" : String(workingOrdinal ?? (setIndex + 1))
        let setColor: Color = row.type == .warmUp ? .orange : .primary
        let weightText: String = AppFormatting.formatSignedWeightCell(row.weight, kind: kind)
        let repsText: String = row.reps.map(String.init) ?? "—"
        let rirText: String = row.rir.map(String.init) ?? "—"
        let prevText: String = {
            guard row.type == .working,
                let ord = workingOrdinal,
                ord - 1 < item.previousSets.count
            else { return "—" }
            return AppFormatting.formatSetCompact(item.previousSets[ord - 1], unit: store.weightUnit, kind: kind)
        }()
        let checkSymbol = row.isCompleted ? "checkmark.circle.fill" : "checkmark.circle"
        let checkColor: Color = row.isCompleted
            ? AppTheme.completedAccentText(for: colorScheme)
            : (isNext ? Color.accentColor : Color.secondary.opacity(0.35))
        let checkAccessibility: String = row.isCompleted
            ? String(localized: "Uncheck set")
            : (isNext ? String(localized: "Log set") : String(localized: "Complete previous set first"))
        let rowBg: Color = row.isCompleted ? AppTheme.completedRowBackground(for: colorScheme) : .clear

        return HStack(spacing: 6) {
            Text(setLabel)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(setColor)
                .frame(width: 34, alignment: .leading)

            Text(prevText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .weight)
            } label: {
                Text(weightText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .frame(width: 64)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .disabled(kind == .bodyweight)
            .accessibilityLabel(String(localized: "Weight"))

            Button {
                inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .reps)
            } label: {
                Text(repsText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .frame(width: 56)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Reps"))

            if showRIR {
                Button {
                    inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .rir)
                } label: {
                    Text(rirText)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .frame(width: 40)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "RIR"))
            }

            if isEditingSets {
                Button(role: .destructive) {
                    viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.red)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Delete set"))
            } else {
                Button {
                    let wasCompleted = row.isCompleted
                    viewModel.toggleCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
                    if !wasCompleted && viewModel.exercises[exerciseIndex].sets[setIndex].isCompleted {
                        hapticSuccessCount += 1
                        announce(viewModel.lastAnnouncement)
                    }
                } label: {
                    Image(systemName: checkSymbol)
                        .font(.title2)
                        .foregroundStyle(checkColor)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(!canCheck)
                .accessibilityLabel(checkAccessibility)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(rowBg))
        .contextMenu {
            Button(role: .destructive) {
                viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
            } label: {
                Label(String(localized: "Delete set"), systemImage: "trash")
            }
        }
    }

    private var emptyWorkoutPrompt: some View {
        ContentUnavailableView {
            Label(String(localized: "Free workout"), systemImage: "plus.circle")
        } description: {
            Text(String(localized: "Add an exercise to begin recording sets. Free workouts never shift your plan cycle."))
        } actions: {
            Button(String(localized: "Add exercise")) {
                showAddExercise = true
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 40)
    }

    private func undoBanner(_ undo: DeletedSetUndo) -> some View {
        HStack {
            Text(String(localized: "Set deleted"))
                .font(.subheadline.weight(.medium))
            Spacer()
            Button(String(localized: "Undo")) {
                viewModel.restoreDeletedSet(store: store)
            }
            .fontWeight(.semibold)
            Button {
                viewModel.dismissUndo()
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(String(localized: "Dismiss"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlassChrome(in: Capsule())
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var restTimerPill: some View {
        switch restTimer.state {
        case .idle:
            EmptyView()
        case .running:
            HStack(spacing: 10) {
                Image(systemName: "timer")
                    .foregroundStyle(.tint)
                Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                    .font(.headline.monospacedDigit())
                Spacer()
                Button("−15 s") {
                    restTimer.adjust(by: -15, sessionId: viewModel.sessionId)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(String(localized: "Subtract 15 seconds"))

                Button("+15 s") {
                    restTimer.adjust(by: 15, sessionId: viewModel.sessionId)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(String(localized: "Add 15 seconds"))

                Button {
                    restTimer.cancelAndDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .frame(minWidth: 32, minHeight: 32)
                }
                .accessibilityLabel(String(localized: "Dismiss rest timer"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlassChrome(in: Capsule(), tint: Color.accentColor.opacity(0.18))
            .padding(.horizontal)
            .padding(.bottom, 8)

        case .finished:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                Text(String(localized: "Rest finished"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                Spacer()
                Button("+15 s") {
                    restTimer.adjust(by: 15, sessionId: viewModel.sessionId)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("+30 s") {
                    restTimer.adjust(by: 30, sessionId: viewModel.sessionId)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    restTimer.cancelAndDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .frame(minWidth: 32, minHeight: 32)
                }
                .accessibilityLabel(String(localized: "Dismiss rest timer"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlassChrome(in: Capsule(), tint: Color.green.opacity(0.28))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private func allWorkingDone(_ item: ActiveExerciseItem) -> Bool {
        let working = item.sets.filter { $0.type == .working }
        return !working.isEmpty && working.allSatisfy(\.isCompleted)
    }

    private func workingSetOrdinal(in sets: [ActiveSetRow], at index: Int) -> Int? {
        guard sets[index].type == .working else { return nil }
        return sets[...index].filter { $0.type == .working }.count
    }

    private func pillAccessibilityLabel(index: Int, item: ActiveExerciseItem) -> String {
        let name = store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name ?? ""
        if allWorkingDone(item) {
            return String(localized: "\(name), completed")
        }
        return name
    }

    private func nextDisplayWeight(for item: ActiveExerciseItem, exerciseIndex: Int) -> Double? {
        if let nextIdx = viewModel.nextUnloggedSetIndex(for: exerciseIndex),
            let w = item.sets[nextIdx].weight
        {
            return w
        }
        return item.sets.last(where: { $0.type == .working && $0.weight != nil })?.weight
            ?? item.sets.first(where: { $0.weight != nil })?.weight
    }

    private func announce(_ message: String) {
        guard !message.isEmpty else { return }
        AccessibilityNotification.Announcement(message).post()
    }
}
