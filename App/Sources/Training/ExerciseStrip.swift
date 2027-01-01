import GymCore
import SwiftUI

/// The exercises of the running workout as pills with their name, or as the main image of their variant. Supersets
/// are visually linked. A long press and drag reorders.
struct ExerciseStrip: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: ActiveWorkoutViewModel
    let onAddExercise: () -> Void
    let onRemove: (_ index: Int) -> Void

    /// Side of an exercise that is shown as an image.
    @ScaledMetric(relativeTo: .caption) private var scaledImageSide: CGFloat = 52

    @State private var reorderHapticCount = 0
    @State private var reorderDrag: ExerciseReorderDrag?
    @State private var pillFrames: [UUID: CGRect] = [:]
    @State private var scroll = ExerciseStripScroll()
    @State private var scrollPosition = ScrollPosition()
    @State private var autoScrollTicker = FrameTicker()

    nonisolated private static let stripSpace = "exerciseStrip"
    nonisolated private static let stripViewportSpace = "exerciseStripViewport"

    var body: some View {
        let grouped = buildPagerGroups()
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ExerciseReorderLayout.spacing) {
                    ForEach(grouped) { group in
                        if group.members.count > 1 {
                            supersetPillGroup(members: group.members)
                        } else if let member = group.members.first {
                            singleExercisePill(member, insideGroup: false)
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
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: ExerciseStripScroll.self) {
                ExerciseStripScroll(
                    offset: $0.contentOffset.x,
                    maxOffset: $0.contentSize.width - $0.containerSize.width,
                    width: $0.containerSize.width
                )
            } action: { _, new in
                // While the strip scrolls by itself, its own offset is ahead of the reported one.
                if !autoScrollTicker.isRunning { scroll = new }
            }
            .onDisappear { autoScrollTicker.stop() }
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

    private func supersetPillGroup(members: [PagerMember]) -> some View {
        // While a pill is dragged the pills move independently, so the shared capsule is hidden.
        let isReordering = reorderDrag != nil
        // The corners of an image would stick out of a capsule.
        let hasImage = members.contains { store.mainImage(of: $0.item.variantId) != nil }
        let shape =
            hasImage
            ? AnyShape(RoundedRectangle(cornerRadius: imageSide * 0.25 + 6, style: .continuous))
            : AnyShape(Capsule())
        return HStack(spacing: 4) {
            ForEach(Array(members.enumerated()), id: \.element.index) { offset, member in
                if offset > 0 {
                    Image(systemName: "link")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tint)
                        .opacity(isReordering ? 0 : 1)
                        .accessibilityHidden(true)
                }
                singleExercisePill(member, insideGroup: true)
            }
        }
        .padding(hasImage ? 6 : 3)
        .background(
            shape
                .fill(Color.accentColor.opacity(0.12))
                .overlay(shape.stroke(Color.accentColor.opacity(0.35), lineWidth: 1))
                .opacity(isReordering ? 0 : 1)
        )
        // A pill dragged out of the superset stays above the others.
        .zIndex(members.contains { $0.item.id == reorderDrag?.exerciseId } ? 1 : 0)
    }

    private func singleExercisePill(_ member: PagerMember, insideGroup: Bool) -> some View {
        let idx = member.index
        let item = member.item
        let isSelected = idx == viewModel.selectedExerciseIndex
        let isDragged = reorderDrag?.exerciseId == item.id
        let mainImage = store.mainImage(of: item.variantId)

        return Group {
            if let mainImage {
                imagePill(mainImage, item: item, index: idx, isSelected: isSelected)
            } else {
                textPill(item, index: idx, isSelected: isSelected, insideGroup: insideGroup)
            }
        }
        .contentShape(Rectangle())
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
            ExerciseReorderGesture(viewport: Self.stripViewportSpace) { phase, fingerX in
                handleReorder(exerciseId: item.id, phase: phase, fingerX: fingerX)
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            viewModel.selectedExerciseIndex = idx
        }
        .accessibilityLabel(pillAccessibilityLabel(item: item, hasImage: mainImage != nil))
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

    /// Selected, completed and skipped exercises differ by a frame or a symbol, not by color alone.
    private func imagePill(
        _ mainImage: MainImage,
        item: ActiveExerciseItem,
        index: Int,
        isSelected: Bool
    ) -> some View {
        let isDone = allWorkingDone(item)
        let shape = RoundedRectangle(cornerRadius: imageSide * 0.25, style: .continuous)
        return MainImageView(mainImage: mainImage, maximumSide: imageSide)
            .frame(width: imageSide, height: imageSide)
            .opacity(item.isSkipped ? 0.45 : 1)
            .clipShape(shape)
            .overlay {
                if isSelected {
                    shape.inset(by: -3).stroke(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(viewModel.pillLabel(for: index))
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(
                        isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                        in: Capsule()
                    )
                    .overlay(Capsule().strokeBorder(Color(.separator), lineWidth: 0.5))
                    .offset(x: -4, y: 4)
            }
            .overlay(alignment: .topTrailing) {
                if isDone || item.isSkipped {
                    Image(systemName: isDone ? "checkmark" : "forward.end.fill")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(isDone ? Color(.systemBackground) : .white)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(
                            isDone
                                ? AppTheme.completedAccentText(for: colorScheme) : Color(.darkGray),
                            in: Circle()
                        )
                        .offset(x: 4, y: -4)
                }
            }
            // Keeps the frame and the badges apart from the neighbors.
            .padding(.horizontal, 3)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var imageSide: CGFloat { min(scaledImageSide, 76) }

    private func textPill(
        _ item: ActiveExerciseItem,
        index: Int,
        isSelected: Bool,
        insideGroup: Bool
    ) -> some View {
        let isDone = allWorkingDone(item)
        let exerciseName =
            store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name
            ?? String(appLocalized: "Exercise")
        let labelText = "\(viewModel.pillLabel(for: index)). \(exerciseName)"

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
    }

    private func pillAccessibilityLabel(item: ActiveExerciseItem, hasImage: Bool) -> String {
        let exerciseName =
            store.snapshot.exercises.first(where: { $0.id == item.exerciseId })?.name ?? ""
        // An image shows neither of the names.
        let variantName = hasImage ? store.variantLabel(id: item.variantId) : nil
        let name = [exerciseName, variantName].compactMap(\.self).joined(separator: ", ")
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

    private var reorderAnimation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.22)
    }

    private func handleReorder(
        exerciseId: UUID,
        phase: ExerciseReorderGesture.Phase,
        fingerX: CGFloat
    ) {
        switch phase {
        case .began:
            guard let index = viewModel.exercises.firstIndex(where: { $0.id == exerciseId }) else {
                return
            }
            withAnimation(reorderAnimation) {
                reorderDrag = ExerciseReorderDrag(
                    exerciseId: exerciseId,
                    sourceIndex: index,
                    startX: fingerX + scroll.offset,
                    fingerX: fingerX,
                    targetIndex: index
                )
            }
            reorderHapticCount += 1
        case .changed:
            guard reorderDrag?.exerciseId == exerciseId else { return }
            reorderDrag?.fingerX = fingerX
            updateReorderPreview()
            updateAutoScroll()
        case .ended:
            autoScrollTicker.stop()
            guard let drag = reorderDrag, drag.exerciseId == exerciseId else { return }
            withAnimation(reorderAnimation) {
                viewModel.moveExercise(from: drag.sourceIndex, to: drag.targetIndex)
                reorderDrag = nil
            }
        case .cancelled:
            autoScrollTicker.stop()
            withAnimation(reorderAnimation) {
                reorderDrag = nil
            }
        }
    }

    /// Keeps the dragged pill under the finger and moves the others aside, after the finger or the strip moved.
    private func updateReorderPreview() {
        guard let drag = reorderDrag else { return }
        let translation = drag.fingerX + scroll.offset - drag.startX
        let target = ExerciseReorderLayout.targetIndex(
            source: drag.sourceIndex,
            translation: translation,
            frames: viewModel.exercises.map { pillFrames[$0.id] ?? .zero }
        )
        reorderDrag?.translation = translation
        if target != drag.targetIndex {
            withAnimation(reorderAnimation) {
                reorderDrag?.targetIndex = target
            }
            reorderHapticCount += 1
        }
    }

    private var autoScrollVelocity: CGFloat {
        guard let drag = reorderDrag else { return 0 }
        return ExerciseStripAutoScroll.velocity(
            fingerX: drag.fingerX,
            width: scroll.width,
            reduceMotion: reduceMotion
        )
    }

    /// Scrolls while the finger is close to an edge, also when it rests there.
    private func updateAutoScroll() {
        if autoScrollVelocity == 0 {
            autoScrollTicker.stop()
        } else if !autoScrollTicker.isRunning {
            autoScrollTicker.start { autoScroll(for: $0) }
        }
    }

    private func autoScroll(for duration: TimeInterval) {
        let offset = ExerciseStripAutoScroll.offset(
            after: duration,
            velocity: autoScrollVelocity,
            in: scroll
        )
        guard offset != scroll.offset else {
            autoScrollTicker.stop()
            return
        }
        scroll.offset = offset
        scrollPosition.scrollTo(x: offset)
        updateReorderPreview()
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
