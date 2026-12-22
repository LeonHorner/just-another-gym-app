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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
    @State private var showExerciseDetails = false
    @State private var isEditingSets = false
    @State private var hapticSuccessCount = 0
    @State private var reorderHapticCount = 0
    @State private var dropTargetExerciseId: UUID?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topExerciseStrip

                if viewModel.exercises.isEmpty {
                    ScrollView {
                        emptyWorkoutPrompt
                            .padding(.horizontal)
                            .padding(.vertical, 12)
                    }
                } else {
                    TabView(selection: $viewModel.selectedExerciseIndex) {
                        ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) { index, item in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    exerciseHeaderCard(item: item, index: index)

                                    if item.variantId == nil, let gymId = viewModel.gymId {
                                        missingGymVariantCard(item: item, index: index, gymId: gymId)
                                    } else {
                                        setTableCard(item: item, exerciseIndex: index)
                                    }
                                }
                                .padding(.horizontal)
                                .padding(.vertical, 12)
                            }
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: viewModel.selectedExerciseIndex) { _, _ in
                        isEditingSets = false
                    }
                }

                if let undo = viewModel.undoDeletedSet {
                    undoBanner(undo)
                }

                restTimerPill

                if let index = validCurrentIndex {
                    let item = viewModel.exercises[index]
                    if !(item.variantId == nil && viewModel.gymId != nil) {
                        bottomActionBar(item: item, index: index)
                    }
                }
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
                        Text(toolbarTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(
                            String(
                                localized: "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount) sets"
                            )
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
            .sensoryFeedback(.impact(flexibility: .soft), trigger: reorderHapticCount)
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
            .sheet(isPresented: $showExerciseDetails) {
                if let index = validCurrentIndex {
                    ActiveExerciseDetailSheet(viewModel: viewModel, exerciseIndex: index)
                }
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

    private var toolbarTitle: String {
        if let gymId = viewModel.gymId,
            let gym = store.snapshot.gyms.first(where: { $0.id == gymId })
        {
            return "\(viewModel.title) · \(gym.name)"
        }
        return viewModel.title
    }

    private var validCurrentIndex: Int? {
        viewModel.exercises.indices.contains(viewModel.selectedExerciseIndex)
            ? viewModel.selectedExerciseIndex
            : nil
    }

    // MARK: - Top exercise pill strip (names visible, supersets visually linked)

    private var topExerciseStrip: some View {
        let grouped = buildPagerGroups()
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(grouped) { group in
                        if group.indices.count > 1 {
                            supersetPillGroup(indices: group.indices)
                        } else if let idx = group.indices.first {
                            singleExercisePill(index: idx, insideGroup: false)
                        }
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
            .onChange(of: viewModel.selectedExerciseIndex) { _, newIdx in
                if reduceMotion {
                    proxy.scrollTo(newIdx, anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private func buildPagerGroups() -> [PagerGroup] {
        var groups: [PagerGroup] = []
        var idx = 0
        while idx < viewModel.exercises.count {
            let currentGroup = viewModel.exercises[idx].supersetGroup
            if let currentGroup {
                var members = [idx]
                var next = idx + 1
                while next < viewModel.exercises.count && viewModel.exercises[next].supersetGroup == currentGroup {
                    members.append(next)
                    next += 1
                }
                groups.append(PagerGroup(id: "g-\(idx)", indices: members))
                idx = next
            } else {
                groups.append(PagerGroup(id: "s-\(idx)", indices: [idx]))
                idx += 1
            }
        }
        return groups
    }

    private func supersetPillGroup(indices: [Int]) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(indices.enumerated()), id: \.element) { offset, exIdx in
                if offset > 0 {
                    Image(systemName: "link")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                singleExercisePill(index: exIdx, insideGroup: true)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.accentColor.opacity(0.12))
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
        )
    }

    private func singleExercisePill(index idx: Int, insideGroup: Bool) -> some View {
        let item = viewModel.exercises[idx]
        let isSelected = idx == viewModel.selectedExerciseIndex
        let isDropTarget = dropTargetExerciseId == item.id
        let isDone = allWorkingDone(item)
        let exerciseName = store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name
            ?? String(localized: "Exercise")
        let labelText = "\(viewModel.pillLabel(for: idx)). \(exerciseName)"

        let fgColor: Color = isSelected
            ? .white
            : (isDone ? AppTheme.completedAccentText(for: colorScheme) : (item.isSkipped ? .secondary : .primary))
        let bgColor: Color = isSelected
            ? Color.accentColor
            : (isDone ? AppTheme.completedRowBackground(for: colorScheme) : Color(.secondarySystemGroupedBackground))

        return Button {
            isEditingSets = false
            viewModel.selectedExerciseIndex = idx
        } label: {
            HStack(spacing: 5) {
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                }
                Text(labelText)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 280 : 190)
            .frame(minHeight: insideGroup ? 38 : 44)
            .foregroundStyle(fgColor)
            .background(Capsule().fill(bgColor))
            .overlay {
                if isDropTarget {
                    Capsule().strokeBorder(Color.accentColor, lineWidth: 2)
                } else if isDone && !isSelected {
                    Capsule().strokeBorder(AppTheme.completedAccentText(for: colorScheme).opacity(0.45), lineWidth: 1)
                } else if item.supersetGroup != nil && !isSelected && !insideGroup {
                    Capsule().strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5)
                }
            }
            .scaleEffect(isDropTarget && !reduceMotion ? 1.04 : 1.0)
        }
        .id(idx)
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .dropDestination(for: String.self) { droppedIds, _ in
            guard let idString = droppedIds.first,
                let draggedId = UUID(uuidString: idString),
                let sourceIdx = viewModel.exercises.firstIndex(where: { $0.id == draggedId }),
                sourceIdx != idx
            else {
                dropTargetExerciseId = nil
                return false
            }
            viewModel.moveExercise(from: sourceIdx, to: idx)
            reorderHapticCount += 1
            dropTargetExerciseId = nil
            return true
        } isTargeted: { isTargeted in
            if isTargeted {
                dropTargetExerciseId = item.id
            } else if dropTargetExerciseId == item.id {
                dropTargetExerciseId = nil
            }
        }
        .accessibilityLabel(pillAccessibilityLabel(index: idx, item: item))
        .accessibilityHint(String(localized: "Long-press and drag to reorder"))
        .accessibilityActions {
            if idx > 0 {
                Button(String(localized: "Move earlier")) {
                    viewModel.moveExercise(from: idx, to: idx - 1)
                }
            }
            if idx < viewModel.exercises.count - 1 {
                Button(String(localized: "Move later")) {
                    viewModel.moveExercise(from: idx, to: idx + 1)
                }
            }
        }
    }

    // MARK: - Exercise header (tappable for details)

    private func exerciseHeaderCard(item: ActiveExerciseItem, index: Int) -> some View {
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
                    exerciseTitleButton(exercise: exercise, variant: variant, item: item)
                    supersetButton(item: item, index: index)
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    exerciseTitleButton(exercise: exercise, variant: variant, item: item)
                    supersetButton(item: item, index: index)
                }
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
                                Text(String(localized: "Superset with \(partnersText)"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                            Button(String(localized: "Split")) {
                                viewModel.splitSuperset(exerciseIndex: index)
                            }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "link")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tint)
                            Text(String(localized: "Superset with \(partnersText)"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .lineLimit(1)
                            Spacer()
                            Button(String(localized: "Split")) {
                                viewModel.splitSuperset(exerciseIndex: index)
                            }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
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

            if let settings = variant?.settings, !settings.isEmpty {
                Button {
                    showExerciseDetails = true
                } label: {
                    Label(settings, systemImage: "slider.horizontal.3")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }

            if let variant,
                let cueWeight = nextDisplayWeight(for: item, exerciseIndex: index),
                let breakdown = variant.machineLoadBreakdown(forLoggedWeight: cueWeight)
            {
                let baseFormatted = AppFormatting.formatNumber(breakdown.baseWeight)
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(
                                AppFormatting.formatMachineLoadCue(breakdown, unit: store.weightUnit),
                                systemImage: "scalemass"
                            )
                            .fontWeight(.semibold)
                            Text(String(localized: "(base \(baseFormatted) \(store.weightUnit.rawValue))"))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "scalemass")
                            Text(AppFormatting.formatMachineLoadCue(breakdown, unit: store.weightUnit))
                                .fontWeight(.semibold)
                            Text(String(localized: "(base \(baseFormatted) \(store.weightUnit.rawValue))"))
                                .foregroundStyle(.secondary)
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

            Text(AppFormatting.rationaleText(item.rationale))
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let resetWeight = item.stagnationResetWeight, !item.stagnationHandled {
                let formattedReset = AppFormatting.formatWeight(
                    resetWeight,
                    kind: variant?.weightKind ?? .absolute,
                    unit: store.weightUnit
                )
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(String(localized: "Reset to \(formattedReset) is optional and applies only after you confirm."))
                            .font(.footnote.weight(.medium))
                    }
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) {
                            stagnationButtons(formattedReset: formattedReset, index: index)
                        }
                    } else {
                        HStack(spacing: 8) {
                            stagnationButtons(formattedReset: formattedReset, index: index)
                        }
                    }
                }
                .foregroundStyle(AppTheme.warningText(for: colorScheme))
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
        if item.supersetGroup == nil && viewModel.exercises.count >= 2 {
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

    private func exerciseTitleButton(exercise: Exercise?, variant: Variant?, item: ActiveExerciseItem) -> some View {
        Button {
            showExerciseDetails = true
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(exercise?.name ?? String(localized: "Exercise"))
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Image(systemName: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(.tint)
                    }
                    if let variant {
                        Text(
                            String(
                                localized: "\(AppFormatting.localizedEquipment(variant.equipment)) · \(AppFormatting.formatRepRange(item.repRange)) reps"
                            )
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    } else {
                        Text(String(localized: "No variant assigned for this gym"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "Opens exercise and machine details"))
    }

    @ViewBuilder
    private func stagnationButtons(formattedReset: String, index: Int) -> some View {
        Button {
            viewModel.applyStagnationReset(exerciseIndex: index)
        } label: {
            Text(String(localized: "Reset to \(formattedReset)"))
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)

        Button {
            viewModel.dismissStagnation(exerciseIndex: index)
        } label: {
            Text(String(localized: "Keep current"))
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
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
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 6)

            if !dynamicTypeSize.isAccessibilitySize {
                // Column headers
                HStack(spacing: 6) {
                    Text(String(localized: "SET"))
                        .frame(width: 36, alignment: .center)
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
            }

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

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 8) {
                        addSetButtons(exerciseIndex: exerciseIndex)
                    }
                } else {
                    HStack(spacing: 10) {
                        addSetButtons(exerciseIndex: exerciseIndex)
                    }
                }
            }
            .padding(.top, 6)
        }
        .solidCardStyle()
    }

    @ViewBuilder
    private func addSetButtons(exerciseIndex: Int) -> some View {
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
        let setBadgeFG: Color = {
            if row.type == .warmUp { return .orange }
            if row.isCompleted { return AppTheme.completedAccentText(for: colorScheme) }
            if isNext { return Color.accentColor }
            return .secondary
        }()
        let setBadgeBG: Color = {
            if row.type == .warmUp { return Color.orange.opacity(0.16) }
            if row.isCompleted { return AppTheme.completedAccentText(for: colorScheme).opacity(0.16) }
            if isNext { return Color.accentColor.opacity(0.14) }
            return Color(.tertiarySystemFill)
        }()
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
        let checkAccessibility: String = row.isCompleted
            ? String(localized: "Uncheck set")
            : (isNext ? String(localized: "Log set") : String(localized: "Complete previous set first"))
        let rowBg: Color = row.isCompleted ? AppTheme.completedRowBackground(for: colorScheme) : .clear

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibleSetRowView(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    row: row,
                    kind: kind,
                    showRIR: showRIR,
                    isNext: isNext,
                    canCheck: canCheck,
                    setLabel: setLabel,
                    setBadgeFG: setBadgeFG,
                    setBadgeBG: setBadgeBG,
                    prevText: prevText,
                    weightText: weightText,
                    repsText: repsText,
                    rirText: rirText,
                    checkAccessibility: checkAccessibility
                )
            } else {
                compactSetRowView(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    row: row,
                    kind: kind,
                    showRIR: showRIR,
                    isNext: isNext,
                    canCheck: canCheck,
                    setLabel: setLabel,
                    setBadgeFG: setBadgeFG,
                    setBadgeBG: setBadgeBG,
                    prevText: prevText,
                    weightText: weightText,
                    repsText: repsText,
                    rirText: rirText,
                    checkAccessibility: checkAccessibility
                )
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 8 : 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(rowBg))
        .contextMenu {
            Button(role: .destructive) {
                viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
            } label: {
                Label(String(localized: "Delete set"), systemImage: "trash")
            }
        }
    }

    private func compactSetRowView(
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        showRIR: Bool,
        isNext: Bool,
        canCheck: Bool,
        setLabel: String,
        setBadgeFG: Color,
        setBadgeBG: Color,
        prevText: String,
        weightText: String,
        repsText: String,
        rirText: String,
        checkAccessibility: String
    ) -> some View {
        HStack(spacing: 6) {
            Text(setLabel)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(setBadgeFG)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(setBadgeBG))
                .frame(width: 36, alignment: .center)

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

            setActionButton(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                row: row,
                kind: kind,
                isNext: isNext,
                canCheck: canCheck,
                checkAccessibility: checkAccessibility
            )
        }
    }

    private func accessibleSetRowView(
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        showRIR: Bool,
        isNext: Bool,
        canCheck: Bool,
        setLabel: String,
        setBadgeFG: Color,
        setBadgeBG: Color,
        prevText: String,
        weightText: String,
        repsText: String,
        rirText: String,
        checkAccessibility: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(setLabel)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(setBadgeFG)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 36, minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(setBadgeBG))

                Text("\(String(localized: "PREV")): \(prevText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                setActionButton(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    row: row,
                    kind: kind,
                    isNext: isNext,
                    canCheck: canCheck,
                    checkAccessibility: checkAccessibility
                )
            }

            VStack(spacing: 6) {
                accessibleInputRow(
                    caption: store.weightUnit.rawValue.uppercased(),
                    value: weightText,
                    accessibilityLabel: String(localized: "Weight"),
                    disabled: kind == .bodyweight
                ) {
                    inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .weight)
                }

                accessibleInputRow(
                    caption: String(localized: "REPS"),
                    value: repsText,
                    accessibilityLabel: String(localized: "Reps"),
                    disabled: false
                ) {
                    inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .reps)
                }

                if showRIR {
                    accessibleInputRow(
                        caption: String(localized: "RIR"),
                        value: rirText,
                        accessibilityLabel: String(localized: "RIR"),
                        disabled: false
                    ) {
                        inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .rir)
                    }
                }
            }
        }
    }

    private func accessibleInputRow(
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
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private func setActionButton(
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        isNext: Bool,
        canCheck: Bool,
        checkAccessibility: String
    ) -> some View {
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
                handleCheckOffTap(exerciseIndex: exerciseIndex, setIndex: setIndex, kind: kind, row: row)
            } label: {
                checkOffBadge(isCompleted: row.isCompleted, isNext: isNext)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(!canCheck)
            .accessibilityLabel(checkAccessibility)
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
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "Set deleted"))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Button {
                            viewModel.dismissUndo()
                        } label: {
                            Image(systemName: "xmark")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel(String(localized: "Dismiss"))
                    }
                    Button {
                        viewModel.restoreDeletedSet(store: store)
                    } label: {
                        Text(String(localized: "Undo"))
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                HStack {
                    Text(String(localized: "Set deleted"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button(String(localized: "Undo")) {
                        viewModel.restoreDeletedSet(store: store)
                    }
                    .fontWeight(.semibold)
                    .frame(minHeight: 44)
                    Button {
                        viewModel.dismissUndo()
                    } label: {
                        Image(systemName: "xmark")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(String(localized: "Dismiss"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .liquidGlassChrome(in: Capsule())
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var restTimerPill: some View {
        switch restTimer.state {
        case .idle:
            EmptyView()
        case .running:
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "timer")
                                .foregroundStyle(.tint)
                            Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                                .font(.headline.monospacedDigit())
                            Spacer()
                            restDismissButton
                        }
                        HStack(spacing: 8) {
                            restAdjustButton(title: "−15 s", delta: -15, label: String(localized: "Subtract 15 seconds"), expand: true)
                            restAdjustButton(title: "+15 s", delta: 15, label: String(localized: "Add 15 seconds"), expand: true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: Color.accentColor.opacity(0.18))
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                            .foregroundStyle(.tint)
                        Text(AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds))
                            .font(.headline.monospacedDigit())
                        Spacer()
                        restAdjustButton(title: "−15 s", delta: -15, label: String(localized: "Subtract 15 seconds"), expand: false)
                        restAdjustButton(title: "+15 s", delta: 15, label: String(localized: "Add 15 seconds"), expand: false)
                        restDismissButton
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .liquidGlassChrome(in: Capsule(), tint: Color.accentColor.opacity(0.18))
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

        case .finished:
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                            Text(String(localized: "Rest finished"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                                .lineLimit(2)
                            Spacer()
                            restDismissButton
                        }
                        HStack(spacing: 8) {
                            restAdjustButton(title: "+15 s", delta: 15, label: String(localized: "Add 15 seconds"), expand: true)
                            restAdjustButton(title: "+30 s", delta: 30, label: String(localized: "Add 30 seconds"), expand: true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: Color.green.opacity(0.28))
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                        Text(String(localized: "Rest finished"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                            .lineLimit(1)
                        Spacer()
                        restAdjustButton(title: "+15 s", delta: 15, label: String(localized: "Add 15 seconds"), expand: false)
                        restAdjustButton(title: "+30 s", delta: 30, label: String(localized: "Add 30 seconds"), expand: false)
                        restDismissButton
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .liquidGlassChrome(in: Capsule(), tint: Color.green.opacity(0.28))
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private func restAdjustButton(title: String, delta: Int, label: String, expand: Bool) -> some View {
        Button {
            restTimer.adjust(by: delta, sessionId: viewModel.sessionId)
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .frame(minWidth: 44, maxWidth: expand ? .infinity : nil, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(label)
    }

    private var restDismissButton: some View {
        Button {
            restTimer.cancelAndDismiss()
        } label: {
            Image(systemName: "xmark")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(String(localized: "Dismiss rest timer"))
    }

    private func handleCheckOffTap(exerciseIndex: Int, setIndex: Int, kind: WeightKind, row: ActiveSetRow) {
        if !row.isCompleted && kind != .bodyweight && row.weight == nil {
            inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .weight)
            return
        }
        if !row.isCompleted && (row.reps ?? 0) <= 0 {
            inputContext = SetInputContext(exerciseIndex: exerciseIndex, setIndex: setIndex, initialField: .reps)
            return
        }
        let wasCompleted = row.isCompleted
        viewModel.toggleCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
        if !wasCompleted && viewModel.exercises[exerciseIndex].sets[setIndex].isCompleted {
            hapticSuccessCount += 1
            announce(viewModel.lastAnnouncement)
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

    private func checkOffBadge(isCompleted: Bool, isNext: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Group {
            if isCompleted {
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
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .frame(width: 34, height: 34)
                    .background(shape.fill(Color(.tertiarySystemFill)))
                    .overlay(shape.strokeBorder(Color(.separator).opacity(0.6), lineWidth: 1))
                    .opacity(0.55)
            }
        }
    }

    @ViewBuilder
    private func bottomActionBar(item: ActiveExerciseItem, index: Int) -> some View {
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }
        let kind = variant?.weightKind ?? .absolute
        let nextSetIndex = viewModel.nextUnloggedSetIndex(for: index)

        VStack(spacing: 6) {
            if let setIdx = nextSetIndex, item.sets.indices.contains(setIdx) {
                let row = item.sets[setIdx]
                let workingOrd = workingSetOrdinal(in: item.sets, at: setIdx)
                let setLabel = row.type == .warmUp ? "W" : String(workingOrd ?? (setIdx + 1))
                let buttonTitle: String = {
                    if kind != .bodyweight, let w = row.weight, let r = row.reps {
                        let wt = AppFormatting.formatWeight(w, kind: kind, unit: store.weightUnit)
                        return String(localized: "Check off set \(setLabel) (\(wt) × \(r))")
                    } else if kind == .bodyweight, let r = row.reps {
                        return String(localized: "Check off set \(setLabel) (BW × \(r))")
                    } else {
                        return String(localized: "Check off set \(setLabel)")
                    }
                }()

                Button {
                    handleCheckOffTap(exerciseIndex: index, setIndex: setIdx, kind: kind, row: row)
                } label: {
                    Label(buttonTitle, systemImage: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            } else if let nextExIdx = viewModel.nextOpenExerciseIndex(after: index) {
                let nextExName = store.snapshot.exercises
                    .first(where: { $0.id == viewModel.exercises[nextExIdx].exerciseId })?.name
                    ?? String(localized: "Exercise")
                Button {
                    isEditingSets = false
                    viewModel.selectedExerciseIndex = nextExIdx
                } label: {
                    Label(String(localized: "Continue to \(nextExName)"), systemImage: "arrow.right")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    showFinishSheet = true
                } label: {
                    Label(String(localized: "Finish workout"), systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func announce(_ message: String) {
        guard !message.isEmpty else { return }
        AccessibilityNotification.Announcement(message).post()
    }
}

private struct PagerGroup: Identifiable {
    let id: String
    let indices: [Int]
}
