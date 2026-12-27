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
/// on-the-fly variant assignment, warm-up additions, and swipe-to-delete with undo.
struct ActiveWorkoutView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Bindable var restTimer: RestTimerController
    let onMinimize: () -> Void
    let onFinished: (WorkoutSession) -> Void
    let onDiscarded: () -> Void

    @State private var inputContext: SetInputContext?
    @State private var showDayOverview = false
    @State private var showAddExercise = false
    @State private var substitutingItemId: UUID?
    @State private var showFinishSheet = false
    @State private var finishAfterOverview = false
    @State private var showLinkSuperset = false
    @State private var showCreateVariant = false
    @State private var showExerciseDetails = false
    @State private var showPlateSets = false
    /// The variant whose machine settings are being edited.
    @State private var settingsVariant: Variant?
    @State private var hapticSuccessCount = 0
    @State private var reorderHapticCount = 0
    @State private var reorderDrag: ExerciseReorderDrag?
    @State private var pillFrames: [UUID: CGRect] = [:]
    @State private var stripWidth: CGFloat = 0
    /// Column widths of the set table, growing with Dynamic Type so header and cells stay aligned.
    @ScaledMetric(relativeTo: .body) private var weightColumnWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var repsColumnWidth: CGFloat = 56
    @ScaledMetric(relativeTo: .body) private var rirColumnWidth: CGFloat = 44

    /// Unit of the gym of this workout.
    private var weightUnit: WeightUnit {
        store.weightUnit(forGym: viewModel.gymId)
    }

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
                        ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) {
                            index,
                            item in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    exerciseHeaderCard(item: item, index: index)

                                    if item.variantId == nil {
                                        missingVariantCard(item: item, index: index)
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
                }

                if viewModel.undoDeletedSet != nil {
                    UndoBanner(message: String(appLocalized: "Set deleted")) {
                        viewModel.restoreDeletedSet(store: store)
                    } onDismiss: {
                        viewModel.dismissUndo()
                    }
                } else if viewModel.undoRemovedExercise != nil {
                    UndoBanner(message: String(appLocalized: "Exercise removed")) {
                        viewModel.restoreRemovedExercise()
                    } onDismiss: {
                        viewModel.dismissUndo()
                    }
                }

                restTimerPill

                if let index = validCurrentIndex {
                    let item = viewModel.exercises[index]
                    if item.variantId != nil || item.isSkipped {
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
                    .accessibilityLabel(String(appLocalized: "Minimize workout"))
                }

                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(toolbarTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(viewModel.startedAt, style: .timer)
                                .monospacedDigit()
                            Text(verbatim: "·")
                            Text(
                                String(
                                    appLocalized:
                                        "\(viewModel.completedWorkingSetCount)/\(viewModel.totalWorkingSetCount) sets"
                                )
                            )
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondaryText)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showDayOverview = true
                    } label: {
                        Image(systemName: "list.bullet")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(String(appLocalized: "Workout overview"))
                }
            }
            .sensoryFeedback(.success, trigger: hapticSuccessCount)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: reorderHapticCount)
            .alert(
                String(appLocalized: "Rest timer notifications"),
                isPresented: $restTimer.showNotificationExplanation
            ) {
                Button(String(appLocalized: "Not now"), role: .cancel) {
                    restTimer.dismissNotificationExplanation()
                }
                Button(String(appLocalized: "Allow notifications")) {
                    restTimer.confirmNotificationPermission()
                }
            } message: {
                Text(
                    String(
                        appLocalized:
                            "Get a local alert when your rest ends while the app is in the background. Everything works without notifications too."
                    )
                )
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
            .sheet(isPresented: $viewModel.showsBreakNotice) {
                BreakNoticeSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showExerciseDetails) {
                if let index = validCurrentIndex {
                    ActiveExerciseDetailSheet(viewModel: viewModel, exerciseIndex: index)
                }
            }
            .sheet(isPresented: $showPlateSets) {
                if let gymId = viewModel.gymId, let variantId = viewModel.currentExercise?.variantId
                {
                    PlateSetPickerSheet(gymId: gymId, variantId: variantId)
                }
            }
            .sheet(item: $settingsVariant) { variant in
                MachineSettingsSheet(
                    variant: variant,
                    exerciseName: store.snapshot.exercises.first { $0.id == variant.exerciseId }?
                        .name
                )
            }
            .sheet(isPresented: $showDayOverview, onDismiss: showFinishSheetIfRequested) {
                DayOverviewSheet(viewModel: viewModel) {
                    finishAfterOverview = true
                }
            }
            .sheet(isPresented: $showAddExercise) {
                AddExerciseSheet { exerciseId in
                    viewModel.addExercise(exerciseId: exerciseId, store: store)
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { substitutingItemId != nil },
                    set: { if !$0 { substitutingItemId = nil } }
                )
            ) {
                AddExerciseSheet(title: String(appLocalized: "Substitute exercise")) { exerciseId in
                    if let index = viewModel.exercises.firstIndex(where: {
                        $0.id == substitutingItemId
                    }) {
                        viewModel.substituteExercise(at: index, with: exerciseId, store: store)
                    }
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
                        if let session = viewModel.saveSession(to: store) {
                            onFinished(session)
                        } else {
                            // The root view reports the storage error; the workout stays active.
                            onMinimize()
                        }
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
                            isPresentedModally: true,
                            weightUnit: weightUnit
                        ) { saved in
                            viewModel.refreshVariant(saved, forExerciseAt: index, store: store)
                        }
                    }
                }
            }
        }
    }

    /// The finish sheet can only be presented once the overview is gone.
    private func showFinishSheetIfRequested() {
        guard finishAfterOverview else { return }
        finishAfterOverview = false
        showFinishSheet = true
    }

    private var currentGym: Gym? {
        store.snapshot.gyms.first { $0.id == viewModel.gymId }
    }

    private var toolbarTitle: String {
        if let gym = currentGym {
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

    nonisolated private static let stripSpace = "exerciseStrip"
    nonisolated private static let stripViewportSpace = "exerciseStripViewport"

    private var topExerciseStrip: some View {
        let grouped = buildPagerGroups()
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ExerciseReorderLayout.spacing) {
                    ForEach(grouped) { group in
                        if group.members.count > 1 {
                            supersetPillGroup(members: group.members, scrollProxy: proxy)
                        } else if let member = group.members.first {
                            singleExercisePill(member, insideGroup: false, scrollProxy: proxy)
                        }
                    }

                    Button {
                        showAddExercise = true
                    } label: {
                        Label(String(appLocalized: "Exercise"), systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 44)
                    }
                    .liquidGlassChrome(in: Capsule())
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .coordinateSpace(.named(Self.stripSpace))
            }
            .coordinateSpace(.named(Self.stripViewportSpace))
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                stripWidth = $0
            }
            .onChange(of: viewModel.currentExercise?.id) { _, newId in
                guard let newId else { return }
                if reduceMotion {
                    proxy.scrollTo(newId, anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private func buildPagerGroups() -> [PagerGroup] {
        var groups: [PagerGroup] = []
        for (index, item) in viewModel.exercises.enumerated() {
            let member = PagerMember(index: index, item: item)
            if let group = item.supersetGroup,
                groups.last?.members.last?.item.supersetGroup == group
            {
                groups[groups.count - 1].members.append(member)
            } else {
                groups.append(PagerGroup(id: item.id, members: [member]))
            }
        }
        return groups
    }

    private func supersetPillGroup(members: [PagerMember], scrollProxy: ScrollViewProxy)
        -> some View
    {
        // While a pill is dragged the pills move independently, so the shared capsule is hidden.
        let isReordering = reorderDrag != nil
        return HStack(spacing: 4) {
            ForEach(Array(members.enumerated()), id: \.element.index) { offset, member in
                if offset > 0 {
                    Image(systemName: "link")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tint)
                        .opacity(isReordering ? 0 : 1)
                        .accessibilityHidden(true)
                }
                singleExercisePill(member, insideGroup: true, scrollProxy: scrollProxy)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.accentColor.opacity(0.12))
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1))
                .opacity(isReordering ? 0 : 1)
        )
        // A pill dragged out of the superset stays above the others.
        .zIndex(members.contains { $0.item.id == reorderDrag?.exerciseId } ? 1 : 0)
    }

    private func singleExercisePill(
        _ member: PagerMember,
        insideGroup: Bool,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        let idx = member.index
        let item = member.item
        let isSelected = idx == viewModel.selectedExerciseIndex
        let isDragged = reorderDrag?.exerciseId == item.id
        let isDone = allWorkingDone(item)
        let exerciseName =
            store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name
            ?? String(appLocalized: "Exercise")
        let labelText = "\(viewModel.pillLabel(for: idx)). \(exerciseName)"

        let fgColor: Color =
            isSelected
            ? .white
            : (isDone
                ? AppTheme.completedAccentText(for: colorScheme)
                : (item.isSkipped ? .secondaryText : .primary))
        let bgColor: Color =
            isSelected
            ? Color.accentColor
            : (isDone
                ? AppTheme.completedRowBackground(for: colorScheme)
                : Color(.secondarySystemGroupedBackground))

        return HStack(spacing: 5) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(labelText)
                    .font(.caption.weight(.bold))
                    .strikethrough(item.isSkipped)
                    .lineLimit(1)
                if let variantLabel = store.variantLabel(id: item.variantId) {
                    Text(variantLabel)
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 280 : 190)
        .frame(minHeight: insideGroup ? 38 : 44)
        .foregroundStyle(fgColor)
        .background(Capsule().fill(bgColor))
        .overlay {
            if isDone && !isSelected {
                Capsule().strokeBorder(
                    AppTheme.completedAccentText(for: colorScheme).opacity(0.45),
                    lineWidth: 1
                )
            } else if item.supersetGroup != nil && !isSelected && !insideGroup {
                Capsule().strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5)
            }
        }
        .contentShape(Capsule())
        .scaleEffect(isDragged && !reduceMotion ? 1.06 : 1)
        .shadow(color: .black.opacity(isDragged ? 0.25 : 0), radius: 6, y: 3)
        .offset(x: pillOffset(index: idx, isDragged: isDragged))
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.stripSpace))
        } action: {
            pillFrames[item.id] = $0
        }
        .zIndex(isDragged ? 1 : 0)
        .id(item.id)
        .onTapGesture {
            selectExercise(at: idx)
        }
        .gesture(
            ExerciseReorderGesture(strip: Self.stripSpace, viewport: Self.stripViewportSpace) {
                phase,
                stripX,
                viewportX in
                handleReorder(
                    exerciseId: item.id,
                    phase: phase,
                    stripX: stripX,
                    viewportX: viewportX,
                    scrollProxy: scrollProxy
                )
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            selectExercise(at: idx)
        }
        .accessibilityLabel(pillAccessibilityLabel(index: idx, item: item))
        .accessibilityHint(String(appLocalized: "Long-press and drag to reorder"))
        .accessibilityActions {
            if let earlier = viewModel.exercises.stepTarget(from: idx, later: false) {
                Button(String(appLocalized: "Move earlier")) {
                    viewModel.moveExercise(from: idx, to: earlier)
                }
            }
            if let later = viewModel.exercises.stepTarget(from: idx, later: true) {
                Button(String(appLocalized: "Move later")) {
                    viewModel.moveExercise(from: idx, to: later)
                }
            }
            Button(String(appLocalized: "Remove exercise")) {
                removeExercise(at: idx)
            }
        }
    }

    private func selectExercise(at index: Int) {
        viewModel.selectedExerciseIndex = index
    }

    private func removeExercise(at index: Int) {
        inputContext = nil
        viewModel.removeExercise(at: index)
        announce(String(appLocalized: "Exercise removed"))
    }

    // MARK: - Reordering by long press and drag

    private func pillOffset(index: Int, isDragged: Bool) -> CGFloat {
        guard let drag = reorderDrag else { return 0 }
        if isDragged { return drag.translation }
        return ExerciseReorderLayout.displacement(
            of: index,
            source: drag.sourceIndex,
            target: drag.targetIndex,
            draggedWidth: pillFrames[drag.exerciseId]?.width ?? 0
        )
    }

    private func handleReorder(
        exerciseId: UUID,
        phase: ExerciseReorderGesture.Phase,
        stripX: CGFloat,
        viewportX: CGFloat,
        scrollProxy: ScrollViewProxy
    ) {
        let animation: Animation? = reduceMotion ? nil : .snappy(duration: 0.22)
        switch phase {
        case .began:
            guard let index = viewModel.exercises.firstIndex(where: { $0.id == exerciseId }) else {
                return
            }
            withAnimation(animation) {
                reorderDrag = ExerciseReorderDrag(
                    exerciseId: exerciseId,
                    sourceIndex: index,
                    startX: stripX,
                    targetIndex: index
                )
            }
            reorderHapticCount += 1
        case .changed:
            guard var drag = reorderDrag, drag.exerciseId == exerciseId else { return }
            drag.translation = stripX - drag.startX
            let target = ExerciseReorderLayout.targetIndex(
                source: drag.sourceIndex,
                translation: drag.translation,
                frames: viewModel.exercises.map { pillFrames[$0.id] ?? .zero }
            )
            reorderDrag?.translation = drag.translation
            if target != drag.targetIndex {
                withAnimation(animation) {
                    reorderDrag?.targetIndex = target
                }
                reorderHapticCount += 1
            }
            scrollStripIfNeeded(
                target: target,
                viewportX: viewportX,
                scrollProxy: scrollProxy,
                animation: animation
            )
        case .ended:
            guard let drag = reorderDrag, drag.exerciseId == exerciseId else { return }
            withAnimation(animation) {
                viewModel.moveExercise(from: drag.sourceIndex, to: drag.targetIndex)
                reorderDrag = nil
            }
        case .cancelled:
            withAnimation(animation) {
                reorderDrag = nil
            }
        }
    }

    /// Brings the next pill into view when the finger is close to the edge of the strip.
    private func scrollStripIfNeeded(
        target: Int,
        viewportX: CGFloat,
        scrollProxy: ScrollViewProxy,
        animation: Animation?
    ) {
        let edge: CGFloat = 44
        let next: Int
        let anchor: UnitPoint
        if viewportX > stripWidth - edge {
            next = target + 1
            anchor = .trailing
        } else if viewportX < edge {
            next = target - 1
            anchor = .leading
        } else {
            return
        }
        guard viewModel.exercises.indices.contains(next) else { return }
        withAnimation(animation) {
            scrollProxy.scrollTo(viewModel.exercises[next].id, anchor: anchor)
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
                    exerciseActionsMenu(item: item, index: index)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    exerciseTitleButton(exercise: exercise, variant: variant, item: item)
                    // Level with the first line of the name, without making that line as high as the touch target.
                    exerciseActionsMenu(item: item, index: index)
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
                    settingsVariant = variant
                }
            }

            if let variant, variant.usesPlateCalculator, let gym = currentGym {
                PlateLoadButton(
                    variant: variant,
                    gym: gym,
                    weight: item.nextDisplayWeight,
                    unit: weightUnit
                ) {
                    showPlateSets = true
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
            } else if let reset = resetText(for: item, kind: variant?.weightKind ?? .absolute),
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
                            stagnationButtons(action: reset.action, index: index)
                        }
                    } else {
                        HStack(spacing: 8) {
                            stagnationButtons(action: reset.action, index: index)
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
        .onTapGesture { showExerciseDetails = true }
    }

    private func canLinkSuperset(_ item: ActiveExerciseItem) -> Bool {
        item.supersetGroup == nil && viewModel.exercises.count >= 2
    }

    private func exerciseActionsMenu(item: ActiveExerciseItem, index: Int) -> some View {
        Menu {
            Button {
                showExerciseDetails = true
            } label: {
                Label(String(appLocalized: "Details"), systemImage: "info.circle")
            }
            if canLinkSuperset(item) {
                Button {
                    showLinkSuperset = true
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
                substitutingItemId = item.id
            } label: {
                Label(String(appLocalized: "Swap"), systemImage: "arrow.triangle.2.circlepath")
            }
            Button(role: .destructive) {
                removeExercise(at: index)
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
    private func exerciseTitleButton(
        exercise: Exercise?,
        variant: Variant?,
        item: ActiveExerciseItem
    ) -> some View {
        Button {
            showExerciseDetails = true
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
                                    "\(AppFormatting.localizedEquipment(variant.equipment)) · \(AppFormatting.formatRepRange(item.repRange)) reps"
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
    private func resetText(
        for item: ActiveExerciseItem,
        kind: WeightKind
    ) -> (action: String, explanation: String)? {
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
    private func stagnationButtons(action: String, index: Int) -> some View {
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

    // MARK: - Inline missing variant card

    /// Takes the place of the sets until it is clear which equipment they belong to.
    private func missingVariantCard(item: ActiveExerciseItem, index: Int) -> some View {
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
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                String(
                                    appLocalized:
                                        "Use \(AppFormatting.localizedEquipment(variant.equipment))"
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
                showCreateVariant = true
            } label: {
                Label(String(appLocalized: "Create new variant"), systemImage: "plus")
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
        let nextIndex = item.nextUnloggedSetIndex

        return VStack(spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    setTableTitle
                    addWarmUpButton(exerciseIndex: exerciseIndex)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
            } else {
                HStack {
                    setTableTitle
                    Spacer()
                    addWarmUpButton(exerciseIndex: exerciseIndex)
                }
                .padding(.horizontal, 6)
            }

            if dynamicTypeSize.isAccessibilitySize {
                setRows(
                    item: item,
                    exerciseIndex: exerciseIndex,
                    kind: kind,
                    nextIndex: nextIndex,
                    layout: .stacked
                )
            } else {
                // One layout for the whole table: the first one that shows every value in full.
                ViewThatFits(in: .horizontal) {
                    ForEach([SetRowLayout.previousInColumn, .previousBelow, .stacked], id: \.self) {
                        layout in
                        VStack(spacing: 8) {
                            if layout != .stacked {
                                setTableHeader(layout: layout)
                            }
                            setRows(
                                item: item,
                                exerciseIndex: exerciseIndex,
                                kind: kind,
                                nextIndex: nextIndex,
                                layout: layout
                            )
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                addSetButton(exerciseIndex: exerciseIndex)
                Spacer(minLength: 8)
                removeSetButton(item: item, exerciseIndex: exerciseIndex)
            }
            // The same as in a set row, so that the frame lines up with the set numbers.
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .solidCardStyle()
    }

    private func setTableHeader(layout: SetRowLayout) -> some View {
        HStack(spacing: 6) {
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
                .frame(width: weightColumnWidth, alignment: .center)
            Text(String(appLocalized: "REPS"))
                .frame(width: repsColumnWidth, alignment: .center)
            if store.showRIRColumn {
                Text(String(appLocalized: "RIR"))
                    .frame(width: rirColumnWidth, alignment: .center)
            }
            Color.clear
                .frame(width: 44, height: 0)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondaryText)
        .padding(.horizontal, 6)
    }

    private func setRows(
        item: ActiveExerciseItem,
        exerciseIndex: Int,
        kind: WeightKind,
        nextIndex: Int?,
        layout: SetRowLayout
    ) -> some View {
        ForEach(Array(item.sets.enumerated()), id: \.element.id) { setIdx, row in
            setRowView(
                item: item,
                exerciseIndex: exerciseIndex,
                setIndex: setIdx,
                row: row,
                kind: kind,
                showRIR: store.showRIRColumn,
                isNext: nextIndex == setIdx,
                layout: layout
            )
        }
    }

    private var setTableTitle: some View {
        Text(String(appLocalized: "Sets"))
            .font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    /// Stands above the sets, because a warm-up is added before them.
    private func addWarmUpButton(exerciseIndex: Int) -> some View {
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
    private func addSetButton(exerciseIndex: Int) -> some View {
        Button {
            viewModel.addWorkingSet(exerciseIndex: exerciseIndex)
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

    /// Takes away the last open working set. Logged sets are only deleted one by one.
    private func removeSetButton(item: ActiveExerciseItem, exerciseIndex: Int) -> some View {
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

    /// The next set stands out, an open one can be filled in and a logged one steps back.
    @ViewBuilder
    private func valueBackground(isCompleted: Bool, isNext: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if isNext {
            shape.fill(Color(.secondarySystemGroupedBackground))
                .overlay(shape.strokeBorder(Color.accentColor.opacity(0.3), lineWidth: 1))
        } else if !isCompleted {
            shape.fill(Color(.tertiarySystemFill))
        }
    }

    private func setRowView(
        item: ActiveExerciseItem,
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        showRIR: Bool,
        isNext: Bool,
        layout: SetRowLayout
    ) -> some View {
        let canCheck = viewModel.canCheckOff(exerciseIndex: exerciseIndex, setIndex: setIndex)
        let workingOrdinal = workingSetOrdinal(in: item.sets, at: setIndex)
        let setLabel: String = row.type == .warmUp ? "W" : String(workingOrdinal ?? (setIndex + 1))
        let setBadgeFG: Color = {
            if row.type == .warmUp { return AppTheme.warningText(for: colorScheme) }
            if row.isCompleted { return AppTheme.completedAccentText(for: colorScheme) }
            if isNext { return Color.accentColor }
            return .secondaryText
        }()
        let setBadgeBG: Color = {
            if row.type == .warmUp { return Color.orange.opacity(0.16) }
            if row.isCompleted {
                return AppTheme.completedAccentText(for: colorScheme).opacity(0.16)
            }
            if isNext { return Color.accentColor.opacity(0.14) }
            return Color(.tertiarySystemFill)
        }()
        let weightText: String = AppFormatting.formatSignedWeightCell(
            row.weight,
            kind: kind,
            unit: weightUnit
        )
        let repsText: String = row.reps.map(String.init) ?? "—"
        let rirText: String = row.rir.map(String.init) ?? "—"
        let prevText: String = {
            guard row.type == .working,
                let ord = workingOrdinal,
                ord - 1 < item.previousSets.count
            else { return "—" }
            return AppFormatting.formatSetCompact(
                item.previousSets[ord - 1],
                unit: weightUnit,
                kind: kind
            )
        }()
        let setName =
            row.type == .warmUp
            ? String(appLocalized: "Warm-up")
            : String(appLocalized: "Set \(workingOrdinal ?? setIndex + 1)")
        let checkAction: String =
            row.isCompleted
            ? String(appLocalized: "Uncheck set")
            : (isNext
                ? String(appLocalized: "Log set")
                : String(appLocalized: "Complete previous set first"))
        let checkAccessibility = "\(setName), \(checkAction)"
        let rowBg: Color = isNext ? Color.accentColor.opacity(0.10) : .clear

        return Group {
            if layout == .stacked {
                accessibleSetRowView(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    row: row,
                    kind: kind,
                    showRIR: showRIR,
                    isNext: isNext,
                    canCheck: canCheck,
                    setLabel: setLabel,
                    setName: setName,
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
                    setName: setName,
                    setBadgeFG: setBadgeFG,
                    setBadgeBG: setBadgeBG,
                    prevText: prevText,
                    weightText: weightText,
                    repsText: repsText,
                    rirText: rirText,
                    checkAccessibility: checkAccessibility,
                    layout: layout
                )
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, layout == .stacked ? 8 : 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(rowBg))
        .contextMenu {
            Button(role: .destructive) {
                viewModel.deleteSet(exerciseIndex: exerciseIndex, setIndex: setIndex, store: store)
            } label: {
                Label(String(appLocalized: "Delete set"), systemImage: "trash")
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
        setName: String,
        setBadgeFG: Color,
        setBadgeBG: Color,
        prevText: String,
        weightText: String,
        repsText: String,
        rirText: String,
        checkAccessibility: String,
        layout: SetRowLayout
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            compactSetRowCells(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                row: row,
                kind: kind,
                showRIR: showRIR,
                isNext: isNext,
                canCheck: canCheck,
                setLabel: setLabel,
                setName: setName,
                setBadgeFG: setBadgeFG,
                setBadgeBG: setBadgeBG,
                previousColumnText: layout == .previousInColumn ? prevText : nil,
                weightText: weightText,
                repsText: repsText,
                rirText: rirText,
                checkAccessibility: checkAccessibility
            )
            if layout == .previousBelow && row.type == .working {
                Text("\(String(appLocalized: "PREV")): \(prevText)")
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .padding(.leading, 6)
            }
        }
    }

    private func compactSetRowCells(
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        showRIR: Bool,
        isNext: Bool,
        canCheck: Bool,
        setLabel: String,
        setName: String,
        setBadgeFG: Color,
        setBadgeBG: Color,
        previousColumnText: String?,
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

            if let previousColumnText {
                Text(previousColumnText)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }

            Button {
                inputContext = SetInputContext(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    initialField: .weight
                )
            } label: {
                Text(weightText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 2)
                    .frame(minWidth: weightColumnWidth, minHeight: 44)
                    .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                    .background(valueBackground(isCompleted: row.isCompleted, isNext: isNext))
            }
            .buttonStyle(.plain)
            .disabled(kind == .bodyweight)
            .accessibilityLabel("\(setName), \(String(appLocalized: "Weight"))")
            .accessibilityValue(accessibilityValue(weightText))

            Button {
                inputContext = SetInputContext(
                    exerciseIndex: exerciseIndex,
                    setIndex: setIndex,
                    initialField: .reps
                )
            } label: {
                Text(repsText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 2)
                    .frame(minWidth: repsColumnWidth, minHeight: 44)
                    .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                    .background(valueBackground(isCompleted: row.isCompleted, isNext: isNext))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(setName), \(String(appLocalized: "Reps"))")
            .accessibilityValue(accessibilityValue(repsText))

            if showRIR {
                Button {
                    inputContext = SetInputContext(
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex,
                        initialField: .rir
                    )
                } label: {
                    Text(rirText)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .fixedSize()
                        .frame(minWidth: rirColumnWidth, minHeight: 44)
                        .foregroundStyle(row.isCompleted ? Color.secondaryText : Color.primary)
                        .background(valueBackground(isCompleted: row.isCompleted, isNext: isNext))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(setName), \(String(appLocalized: "RIR"))")
                .accessibilityValue(accessibilityValue(rirText))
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
        setName: String,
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
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(setBadgeBG)
                    )

                Text("\(String(appLocalized: "PREV")): \(prevText)")
                    .font(.caption)
                    .foregroundStyle(.secondaryText)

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
                    caption: weightUnit.rawValue.uppercased(),
                    value: weightText,
                    accessibilityLabel: "\(setName), \(String(appLocalized: "Weight"))",
                    disabled: kind == .bodyweight,
                    isCompleted: row.isCompleted,
                    isNext: isNext
                ) {
                    inputContext = SetInputContext(
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex,
                        initialField: .weight
                    )
                }

                accessibleInputRow(
                    caption: String(appLocalized: "REPS"),
                    value: repsText,
                    accessibilityLabel: "\(setName), \(String(appLocalized: "Reps"))",
                    disabled: false,
                    isCompleted: row.isCompleted,
                    isNext: isNext
                ) {
                    inputContext = SetInputContext(
                        exerciseIndex: exerciseIndex,
                        setIndex: setIndex,
                        initialField: .reps
                    )
                }

                if showRIR {
                    accessibleInputRow(
                        caption: String(appLocalized: "RIR"),
                        value: rirText,
                        accessibilityLabel: "\(setName), \(String(appLocalized: "RIR"))",
                        disabled: false,
                        isCompleted: row.isCompleted,
                        isNext: isNext
                    ) {
                        inputContext = SetInputContext(
                            exerciseIndex: exerciseIndex,
                            setIndex: setIndex,
                            initialField: .rir
                        )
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
        isCompleted: Bool,
        isNext: Bool,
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
            .foregroundStyle(isCompleted ? Color.secondaryText : Color.primary)
            .background(valueBackground(isCompleted: isCompleted, isNext: isNext))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue(value))
    }

    private func accessibilityValue(_ text: String) -> String {
        text == "—" ? String(appLocalized: "Empty") : text
    }

    private func setActionButton(
        exerciseIndex: Int,
        setIndex: Int,
        row: ActiveSetRow,
        kind: WeightKind,
        isNext: Bool,
        canCheck: Bool,
        checkAccessibility: String
    ) -> some View {
        Button {
            handleCheckOffTap(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                kind: kind,
                row: row
            )
        } label: {
            checkOffBadge(isCompleted: row.isCompleted, isNext: isNext)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!canCheck)
        .accessibilityLabel(checkAccessibility)
        // The checkmark symbol adds the trait by itself, also to the next open set.
        .accessibilityRemoveTraits(row.isCompleted ? [] : .isSelected)
    }

    private var emptyWorkoutPrompt: some View {
        ContentUnavailableView {
            Label(String(appLocalized: "Free workout"), systemImage: "plus.circle")
        } description: {
            Text(
                String(
                    appLocalized:
                        "Add an exercise to begin recording sets. Free workouts never shift your plan cycle."
                )
            )
        } actions: {
            Button(String(appLocalized: "Add exercise")) {
                showAddExercise = true
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private var restTimerPill: some View {
        switch restTimer.state {
        case .idle:
            // Offered after the first logged set so a skipped rest can be started again.
            if viewModel.completedSetCount > 0, let event = viewModel.manualRestEvent(store: store),
                event.restSeconds > 0
            {
                Button {
                    restTimer.handleSetRestEvent(
                        sessionId: viewModel.sessionId,
                        event: event,
                        hasRequestedPermission: store.hasRequestedNotificationPermission,
                        onMarkPermissionRequested: { store.markNotificationPermissionRequested() }
                    )
                } label: {
                    Label(
                        String(
                            appLocalized:
                                "Start rest · \(AppFormatting.formatCountdown(seconds: event.restSeconds))"
                        ),
                        systemImage: "timer"
                    )
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .padding(.horizontal)
                .padding(.bottom, 4)
            }
        case .running:
            restTimerBar(
                primaryAdjustment: ("−15 s", -15, String(appLocalized: "Subtract 15 seconds")),
                secondaryAdjustment: ("+15 s", 15, String(appLocalized: "Add 15 seconds"))
            ) {
                Label(
                    AppFormatting.formatCountdown(seconds: restTimer.remainingSeconds),
                    systemImage: "timer"
                )
                .font(.headline.monospacedDigit())
            }
            .foregroundStyle(.white)
            .tint(.white)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(AppTheme.solidGreen)
            )
            .padding(.horizontal)
            .padding(.bottom, 8)
        case .finished:
            restTimerBar(
                primaryAdjustment: ("+15 s", 15, String(appLocalized: "Add 15 seconds")),
                secondaryAdjustment: ("+30 s", 30, String(appLocalized: "Add 30 seconds"))
            ) {
                Label(String(appLocalized: "Rest finished"), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
            }
            .liquidGlassChrome(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .attentionPulse()
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private typealias RestAdjustment = (title: String, delta: Int, label: String)

    /// One row when the status text fits completely, otherwise the adjust buttons move to a second row.
    private func restTimerBar<Status: View>(
        primaryAdjustment: RestAdjustment,
        secondaryAdjustment: RestAdjustment,
        @ViewBuilder status: () -> Status
    ) -> some View {
        let status = status()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                status
                    .fixedSize()
                Spacer(minLength: 6)
                restAdjustButton(primaryAdjustment, expand: false)
                restAdjustButton(secondaryAdjustment, expand: false)
                restDismissButton
            }
            .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    status
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    restDismissButton
                }
                HStack(spacing: 8) {
                    restAdjustButton(primaryAdjustment, expand: true)
                    restAdjustButton(secondaryAdjustment, expand: true)
                }
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 14)
    }

    private func restAdjustButton(_ adjustment: RestAdjustment, expand: Bool) -> some View {
        Button {
            restTimer.adjust(by: adjustment.delta, sessionId: viewModel.sessionId)
        } label: {
            Text(adjustment.title)
                .font(.caption.weight(.bold))
                .frame(minWidth: 44, maxWidth: expand ? .infinity : nil, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(adjustment.label)
    }

    private var restDismissButton: some View {
        Button {
            restTimer.cancelAndDismiss()
        } label: {
            Image(systemName: "xmark")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(String(appLocalized: "Dismiss rest timer"))
    }

    private func handleCheckOffTap(
        exerciseIndex: Int,
        setIndex: Int,
        kind: WeightKind,
        row: ActiveSetRow
    ) {
        if !row.isCompleted,
            let problem = SetInputRules.problem(weight: row.weight, reps: row.reps, kind: kind)
        {
            inputContext = SetInputContext(
                exerciseIndex: exerciseIndex,
                setIndex: setIndex,
                initialField: problem == .missingWeight ? .weight : .reps
            )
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
            return String(appLocalized: "\(name), completed")
        }
        if item.isSkipped {
            return String(appLocalized: "\(name), skipped")
        }
        return name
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
                shape.strokeBorder(Color(.tertiaryLabel), lineWidth: 1.5)
                    .frame(width: 34, height: 34)
            }
        }
    }

    @ViewBuilder
    private func bottomActionBar(item: ActiveExerciseItem, index: Int) -> some View {
        let variant = item.variantId.flatMap { id in store.snapshot.variants.first { $0.id == id } }
        let kind = variant?.weightKind ?? .absolute
        let nextSetIndex = item.isSkipped ? nil : item.nextUnloggedSetIndex

        VStack(spacing: 6) {
            if let setIdx = nextSetIndex {
                let row = item.sets[setIdx]
                let workingOrd = workingSetOrdinal(in: item.sets, at: setIdx)
                let setLabel = row.type == .warmUp ? "W" : String(workingOrd ?? (setIdx + 1))
                let buttonTitle: String = {
                    if kind != .bodyweight, let w = row.weight, let r = row.reps {
                        let wt = AppFormatting.formatWeight(w, kind: kind, unit: weightUnit)
                        return String(appLocalized: "Check off set \(setLabel) (\(wt) × \(r))")
                    } else if kind == .bodyweight, let r = row.reps {
                        return String(appLocalized: "Check off set \(setLabel) (BW × \(r))")
                    } else {
                        return String(appLocalized: "Check off set \(setLabel)")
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
                let nextExName =
                    store.snapshot.exercises
                    .first(where: { $0.id == viewModel.exercises[nextExIdx].exerciseId })?.name
                    ?? String(appLocalized: "Exercise")
                Button {
                    viewModel.selectedExerciseIndex = nextExIdx
                } label: {
                    Label(
                        String(appLocalized: "Continue to \(nextExName)"),
                        systemImage: "arrow.right"
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    showFinishSheet = true
                } label: {
                    Label(
                        String(appLocalized: "Finish workout"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        // Twice the usual size. More would cut off the values and hide the sets behind the button.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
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
    let id: UUID
    var members: [PagerMember]
}

/// Carries the exercise itself: SwiftUI can draw a pill once more after its exercise was removed.
private struct PagerMember {
    let index: Int
    let item: ActiveExerciseItem
}

/// Where the values of the previous session appear in the set table.
private enum SetRowLayout: Hashable {
    /// Own column next to the inputs.
    case previousInColumn
    /// Second line below the inputs when the column would be cut off.
    case previousBelow
    /// Every input on its own line, for large text.
    case stacked
}
