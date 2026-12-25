import GymCore
import SwiftUI

/// A saved workout whose result is shown before returning to the Training tab.
struct CompletedWorkout {
    let title: String
    let startedAt: Date
    let summary: WorkoutSummary
    let weightUnit: WeightUnit
    /// Changes the user can take over into the plan; nil when the workout followed it.
    let planUpdate: PlanUpdate?

    @MainActor
    init(session: WorkoutSession, title: String, store: GymStore, layout: [WorkoutLayoutEntry] = [])
    {
        self.title = title
        startedAt = session.startedAt
        planUpdate = PlanUpdate.detect(
            planVersionId: session.planVersionId,
            trainingDayId: session.trainingDayId,
            workout: layout,
            plans: store.snapshot.plans
        )
        weightUnit = store.weightUnit(forGym: session.gymId)
        summary = WorkoutSummaryEngine.summarize(
            session,
            sessions: store.snapshot.sessions,
            variants: store.snapshot.variants,
            unit: weightUnit
        )
    }
}

/// Celebrates a finished workout and shows its key figures and improvements.
struct WorkoutCompleteView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(HealthSync.self) private var health: HealthSync?
    let workout: CompletedWorkout
    let onDone: () -> Void

    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    @State private var didAppear = false
    @State private var isLoggingWeight = false

    private var summary: WorkoutSummary { workout.summary }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                keyFigures
                if let planUpdate = workout.planUpdate {
                    PlanUpdateCard(update: planUpdate, workoutDate: workout.startedAt)
                }
                if let health, health.problem != nil, health.enabled.contains(.workouts) {
                    Text(
                        String(
                            appLocalized:
                                "Saved in the app, but not written to Apple Health yet. See Settings."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                exerciseOverview
            }
            .padding(.horizontal)
            .padding(.vertical, 24)
        }
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom) {
            Button(action: onDone) {
                Text(String(appLocalized: "Done"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .sensoryFeedback(.success, trigger: didAppear)
        .onAppear { didAppear = true }
        .sheet(isPresented: $isLoggingWeight) {
            BodyWeightEditorSheet(entry: nil, store: store)
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            CompletionCheckmark()
            Text(String(appLocalized: "Workout complete"))
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(workout.title)
                .font(.title3)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
            if summary.improvedExerciseCount > 0 {
                Label(
                    AppFormatting.formatImprovedExerciseCount(summary.improvedExerciseCount),
                    systemImage: "arrow.up.right"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(AppTheme.completedRowBackground(for: colorScheme)))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Key figures

    private var keyFigures: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        let figures = layout {
            keyFigure(
                String(appLocalized: "Duration"),
                value: AppFormatting.formatDuration(seconds: summary.durationSeconds)
            )
            keyFigure(String(appLocalized: "Working sets"), value: "\(summary.workingSetCount)")
            keyFigure(
                String(appLocalized: "Volume"),
                value: AppFormatting.formatVolume(summary.tonnage, unit: workout.weightUnit)
            )
        }
        return VStack(alignment: .leading, spacing: 12) {
            figures
            if tracksBodyWeight {
                WorkoutEnergyLine(
                    startedAt: workout.startedAt,
                    durationSeconds: summary.durationSeconds
                ) {
                    isLoggingWeight = true
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCardStyle()
    }

    private func keyFigure(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    // MARK: - Exercises

    private var exerciseOverview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Exercises"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(summary.exercises) { entry in
                exerciseCard(entry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func exerciseCard(_ entry: ExerciseSummary) -> some View {
        let variant = store.snapshot.variants.first { $0.id == entry.variantId }
        let exercise = variant.flatMap { v in
            store.snapshot.exercises.first { $0.id == v.exerciseId }
        }
        let kind = variant?.weightKind ?? .absolute
        let sets = entry.workingSets.map {
            AppFormatting.formatSetCompact($0, unit: workout.weightUnit, kind: kind)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(exercise?.name ?? String(appLocalized: "Exercise"))
                .font(.body.weight(.semibold))
            if let variantLabel = store.variantLabel(id: entry.variantId) {
                Text(variantLabel)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            Text(sets.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .monospacedDigit()
            ForEach(entry.improvements, id: \.self) { improvement in
                Label(
                    AppFormatting.improvementText(
                        improvement,
                        kind: kind,
                        unit: workout.weightUnit
                    ),
                    systemImage: improvement.isRecord ? "trophy.fill" : "arrow.up.right"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.completedAccentText(for: colorScheme))
            }
            if !entry.hasPreviousSession {
                Text(String(appLocalized: "Logged for the first time"))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCardStyle(cornerRadius: 12)
        .accessibilityElement(children: .combine)
    }
}

/// Checkmark that springs in with a short burst. With Reduce Motion it is simply shown.
private struct CompletionCheckmark: View {
    private static let rayCount = 12

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var isBurst = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 88

    var body: some View {
        ZStack {
            if !reduceMotion {
                ForEach(0..<Self.rayCount, id: \.self) { index in
                    Capsule()
                        .fill(index.isMultiple(of: 2) ? Color.green : Color.accentColor)
                        .frame(width: 5, height: 14)
                        .offset(y: isBurst ? -size * 0.85 : -size * 0.4)
                        .rotationEffect(.degrees(Double(index) / Double(Self.rayCount) * 360))
                        .opacity(isShown && !isBurst ? 1 : 0)
                }
            }
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white, AppTheme.solidGreen)
                .frame(width: size, height: size)
                .scaleEffect(isShown || reduceMotion ? 1 : 0.3)
                .opacity(isShown || reduceMotion ? 1 : 0)
        }
        .frame(width: size * 1.8, height: size * 1.5)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.spring(duration: 0.5, bounce: 0.45)) { isShown = true }
            withAnimation(.easeOut(duration: 0.8).delay(0.25)) { isBurst = true }
        }
    }
}

#Preview {
    let store = GymStore.makePreviewStore(populated: true)
    let session = store.snapshot.sessions.max { $0.startedAt < $1.startedAt }
    WorkoutCompleteView(
        workout: CompletedWorkout(
            session: session ?? WorkoutSession(startedAt: store.now()),
            title: "Push",
            store: store
        ),
        onDone: {}
    )
    .environment(store)
}
