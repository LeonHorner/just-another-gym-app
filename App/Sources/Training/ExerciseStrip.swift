import GymCore
import SwiftUI

/// The exercises of the running workout as pills: names visible, supersets visually linked, reordered by long
/// press and drag.
struct ExerciseStrip: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: ActiveWorkoutViewModel
    let onAddExercise: () -> Void
    let onRemove: (_ index: Int) -> Void

    @State private var reorderHapticCount = 0
    @State private var reorderDrag: ExerciseReorderDrag?
    @State private var pillFrames: [UUID: CGRect] = [:]
    @State private var stripWidth: CGFloat = 0

    nonisolated private static let stripSpace = "exerciseStrip"
    nonisolated private static let stripViewportSpace = "exerciseStripViewport"

    var body: some View {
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
                        onAddExercise()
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
        .sensoryFeedback(.impact(flexibility: .soft), trigger: reorderHapticCount)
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
            viewModel.selectedExerciseIndex = idx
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
            viewModel.selectedExerciseIndex = idx
        }
        .accessibilityLabel(pillAccessibilityLabel(item: item))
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
                onRemove(idx)
            }
        }
    }

    private func pillAccessibilityLabel(item: ActiveExerciseItem) -> String {
        let name = store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name ?? ""
        if allWorkingDone(item) {
            return String(appLocalized: "\(name), completed")
        }
        if item.isSkipped {
            return String(appLocalized: "\(name), skipped")
        }
        return name
    }

    private func allWorkingDone(_ item: ActiveExerciseItem) -> Bool {
        let working = item.sets.filter { $0.type == .working }
        return !working.isEmpty && working.allSatisfy(\.isCompleted)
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
