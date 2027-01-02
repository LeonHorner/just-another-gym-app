import GymCore
import SwiftUI

/// Training tab home screen showing either the neutral 4-choice empty state
/// or the active next-day hero card, gym selector, free-workout button, and recent sessions.
struct HomeView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    @Environment(\.startPlannedWorkout) private var startPlannedWorkout

    /// Planned workouts that are shown at once; all of them are in the plans tab.
    private static let maxPlannedWorkouts = 3

    /// Title of the workout in progress. While set, the primary button resumes it.
    var activeWorkoutTitle: String?
    var onResumeWorkout: () -> Void = {}
    var onOpenPlans: () -> Void = {}
    var onOpenPlannedWorkouts: () -> Void = {}
    var onOpenBackupImport: () -> Void = {}
    var onStartPlanDay: ((PlanVersion, TrainingDay, UUID?) -> Void)?
    var onStartFreeWorkout: ((UUID?) -> Void)?
    var onSelectSession: ((WorkoutSession) -> Void)?

    @State private var showNewGymAlert = false
    @State private var newGymName = ""
    @State private var pendingLaunchNotice: String?
    @State private var showCalendarSheet = false
    @State private var isLoggingWeight = false
    @State private var sessionToDelete: WorkoutSession?
    @State private var openedPlannedWorkoutId: UUID?
    @State private var editedPlannedWorkout: PlannedWorkout?
    /// Chosen in the calendar, which has to close before the workout can open.
    @State private var workoutStartedInCalendar: PlannedWorkout?

    private var selectedGym: Gym? {
        guard let id = store.lastSelectedGymId else { return nil }
        return store.snapshot.gyms.first { $0.id == id }
    }

    private var nextPlanContext: (plan: Plan, version: PlanVersion, cycle: PlanCycleStatus)? {
        guard
            let plan = store.activePlan,
            let version = plan.latestVersion,
            let cycle = store.cycleStatus(of: plan)
        else { return nil }
        return (plan, version, cycle)
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.isEmptyFirstLaunch {
                    firstLaunchEmptyState
                } else {
                    activeHomeScroll
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(appLocalized: "Training"))
            .navigationDestination(item: $openedPlannedWorkoutId) {
                PlannedWorkoutDetailView(workoutId: $0)
            }
            .sheet(item: $editedPlannedWorkout) { workout in
                PlannedWorkoutEditorView(workout: workout)
            }
            .sheet(isPresented: $showCalendarSheet) {
                guard let workout = workoutStartedInCalendar else { return }
                workoutStartedInCalendar = nil
                startPlannedWorkout(workout)
            } content: {
                TrainingCalendarSheet()
                    .environment(\.startPlannedWorkout) { workout in
                        workoutStartedInCalendar = workout
                        showCalendarSheet = false
                    }
            }
            .sheet(isPresented: $isLoggingWeight) {
                BodyWeightEditorSheet(entry: nil, store: store)
            }
            .alert(String(appLocalized: "New gym"), isPresented: $showNewGymAlert) {
                TextField(String(appLocalized: "Gym name"), text: $newGymName)
                Button(String(appLocalized: "Cancel"), role: .cancel) {
                    newGymName = ""
                }
                Button(String(appLocalized: "Add")) {
                    store.addGym(name: newGymName, selectAsCurrent: true)
                    newGymName = ""
                }
                .disabled(newGymName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text(
                    String(
                        appLocalized:
                            "Enter a name. You can assign machines right inside your workout."
                    )
                )
            }
            .alert(
                String(appLocalized: "Ready to start"),
                isPresented: Binding(
                    get: { pendingLaunchNotice != nil },
                    set: { if !$0 { pendingLaunchNotice = nil } }
                )
            ) {
                Button(String(appLocalized: "OK"), role: .cancel) {
                    pendingLaunchNotice = nil
                }
            } message: {
                Text(pendingLaunchNotice ?? "")
            }
        }
    }

    // MARK: - First-launch empty state (4 equal-weight neutral choices)

    private var firstLaunchEmptyState: some View {
        ScrollView {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    String(appLocalized: "Ready to train"),
                    systemImage: "dumbbell",
                    description: Text(
                        String(
                            appLocalized:
                                "Choose how you would like to start. Everything stays on your device."
                        )
                    )
                )
                .padding(.top, 12)

                unitPickerCard

                VStack(spacing: 12) {
                    if let activeWorkoutTitle {
                        resumeWorkoutButton(title: activeWorkoutTitle)
                    } else {
                        emptyChoiceRow(
                            title: String(appLocalized: "Start free workout"),
                            subtitle: String(appLocalized: "Record exercises now without a plan"),
                            systemImage: "plus.circle",
                            action: { triggerFreeWorkout() }
                        )
                    }
                    emptyChoiceRow(
                        title: String(appLocalized: "Create a plan"),
                        subtitle: String(appLocalized: "Build rotating training days"),
                        systemImage: "list.clipboard",
                        action: onOpenPlans
                    )
                    emptyChoiceRow(
                        title: String(appLocalized: "Load backup"),
                        subtitle: String(appLocalized: "Restore a previous backup file"),
                        systemImage: "doc.badge.arrow.up",
                        action: onOpenBackupImport
                    )
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 40)
        }
    }

    private var unitPickerCard: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(appLocalized: "Weight unit"))
                        .font(.subheadline.weight(.medium))
                    unitSegmentedPicker
                }
            } else {
                HStack {
                    Text(String(appLocalized: "Weight unit"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    unitSegmentedPicker
                        .frame(maxWidth: 140)
                }
            }
        }
        .solidCardStyle()
        .padding(.horizontal)
    }

    private var unitSegmentedPicker: some View {
        Picker(
            String(appLocalized: "Weight unit"),
            selection: Binding(
                get: { store.weightUnit },
                set: { store.setWeightUnit($0) }
            )
        ) {
            Text("kg").tag(WeightUnit.kg)
            Text("lb").tag(WeightUnit.lb)
        }
        .pickerStyle(.segmented)
    }

    private func emptyChoiceRow(
        title: String,
        subtitle: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .solidCardStyle()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Active home

    private var activeHomeScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                weekCard

                if let context = nextPlanContext {
                    nextDayHeroCard(
                        plan: context.plan,
                        version: context.version,
                        cycle: context.cycle
                    )
                } else {
                    noActivePlanCard
                }

                plannedWorkoutsSection

                if let version = store.activePlan?.latestVersion, version.days.count > 1 {
                    otherDaysSection(version: version)
                }

                recentSessionsSection
            }
            .padding(.horizontal)
            .padding(.bottom, 40)
        }
    }

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            weeklyRhythm
            if tracksBodyWeight {
                Divider()
                BodyWeightRow { isLoggingWeight = true }
            }
        }
        .solidCardStyle()
    }

    /// Neutral 7-day rhythm strip without streaks or guilt copy. Opens the monthly calendar on tap.
    private var weeklyRhythm: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: store.now())
        let sessionDays = Set(
            store.snapshot.sessions.map { calendar.startOfDay(for: $0.startedAt) }
        )
        let days: [Date] = (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset - 6, to: today)
        }
        let windowStart = days.first ?? today
        let recentCount = store.snapshot.sessions.filter {
            calendar.startOfDay(for: $0.startedAt) >= windowStart
        }.count

        return Button {
            showCalendarSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(appLocalized: "Last 7 days"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondaryText)
                        weeklyRhythmTrailing(recentCount: recentCount)
                    }
                } else {
                    HStack {
                        Text(String(appLocalized: "Last 7 days"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondaryText)
                        Spacer()
                        weeklyRhythmTrailing(recentCount: recentCount)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(days, id: \.self) { date in
                        let trained = sessionDays.contains(date)
                        let isToday = date == today
                        VStack(spacing: 6) {
                            Text(
                                date.formatted(
                                    .dateTime.weekday(.abbreviated).locale(AppFormatting.dateLocale)
                                )
                            )
                            .font(.caption2.weight(isToday ? .bold : .regular))
                            .foregroundStyle(
                                isToday ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondaryText)
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            Circle()
                                .fill(trained ? Color.green : Color(.tertiarySystemFill))
                                .frame(width: 14, height: 14)
                                .overlay {
                                    if isToday {
                                        Circle()
                                            .strokeBorder(Color.accentColor, lineWidth: 1.5)
                                            .frame(width: 22, height: 22)
                                    }
                                }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            trained
                                ? String(
                                    appLocalized:
                                        "\(AppFormatting.formatDate(date, date: .abbreviated, time: .omitted)), trained"
                                )
                                : String(
                                    appLocalized:
                                        "\(AppFormatting.formatDate(date, date: .abbreviated, time: .omitted)), rest day"
                                )
                        )
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(appLocalized: "Opens the training calendar"))
    }

    private func weeklyRhythmTrailing(recentCount: Int) -> some View {
        HStack(spacing: 5) {
            if recentCount > 0 {
                Text(AppFormatting.formatSessionCount(recentCount))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            Image(systemName: "calendar")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }

    private func nextDayHeroCard(plan: Plan, version: PlanVersion, cycle: PlanCycleStatus)
        -> some View
    {
        let day = cycle.nextDay
        return VStack(alignment: .leading, spacing: 14) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                        Text(day.name)
                            .font(.title2.bold())
                    }
                    gymSelectorMenu
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                        Text(day.name)
                            .font(.title2.bold())
                    }
                    Spacer()
                    gymSelectorMenu
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(AppFormatting.formatExerciseCount(day.exercises.count))
                Text(AppFormatting.formatCycle(cycle))
            }
            .font(.subheadline)
            .foregroundStyle(.secondaryText)
            if cycle.isDurationCompleted {
                PlanDurationCompletedText()
            }

            if let activeWorkoutTitle {
                resumeWorkoutButton(title: activeWorkoutTitle)
            } else {
                Button {
                    triggerPlanDay(version: version, day: day)
                } label: {
                    Label(String(appLocalized: "Start \(day.name)"), systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    triggerFreeWorkout()
                } label: {
                    Label(String(appLocalized: "Start free workout"), systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)

                Button {
                    withAnimation { store.skipTrainingDay(day.id, inPlan: plan.id) }
                } label: {
                    Label(
                        String(appLocalized: "Skip \(day.name) in this cycle"),
                        systemImage: "forward.end"
                    )
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderless)
            }

            if let skip = cycle.undoableSkip {
                skippedDayRow(skip, version: version)
            }
        }
        .solidCardStyle()
    }

    private func skippedDayRow(_ skip: SkippedTrainingDay, version: PlanVersion) -> some View {
        let name = version.days.first { $0.id == skip.trainingDayId }?.name ?? ""
        return HStack {
            Label(String(appLocalized: "\(name) skipped"), systemImage: "forward.end.fill")
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            Spacer(minLength: 8)
            Button(String(appLocalized: "Undo")) {
                withAnimation { store.undoSkippedDay(id: skip.id) }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(String(appLocalized: "Undo skipping \(name)"))
        }
    }

    private var noActivePlanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(appLocalized: "Free workout"))
                        .font(.title2.bold())
                    gymSelectorMenu
                }
            } else {
                HStack {
                    Text(String(appLocalized: "Free workout"))
                        .font(.title2.bold())
                    Spacer()
                    gymSelectorMenu
                }
            }
            Text(
                String(
                    appLocalized:
                        "No active training plan yet. Start a free workout or create a plan anytime."
                )
            )
            .font(.subheadline)
            .foregroundStyle(.secondaryText)
            if let activeWorkoutTitle {
                resumeWorkoutButton(title: activeWorkoutTitle)
            } else {
                Button {
                    triggerFreeWorkout()
                } label: {
                    Label(String(appLocalized: "Start free workout"), systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
            }
            Button(action: onOpenPlans) {
                Text(String(appLocalized: "Create a plan"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .solidCardStyle()
    }

    /// Replaces the start buttons while a workout is in progress.
    private func resumeWorkoutButton(title: String) -> some View {
        Button(action: onResumeWorkout) {
            HStack(spacing: 12) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title3.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(appLocalized: "Resume workout"))
                        .font(.headline)
                    Text(String(appLocalized: "In progress: \(title)"))
                        .font(.caption)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.solidGreen)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(appLocalized: "Opens the active workout"))
    }

    private var gymSelectorMenu: some View {
        Menu {
            Button {
                store.setLastSelectedGym(nil)
            } label: {
                Label(
                    String(appLocalized: "No gym"),
                    systemImage: store.lastSelectedGymId == nil ? "checkmark" : ""
                )
            }

            if !store.snapshot.activeGyms.isEmpty {
                Divider()
                ForEach(store.snapshot.activeGyms) { gym in
                    Button {
                        store.setLastSelectedGym(gym.id)
                    } label: {
                        Label(
                            gym.name,
                            systemImage: store.lastSelectedGymId == gym.id ? "checkmark" : ""
                        )
                    }
                }
            }

            Divider()
            Button {
                newGymName = ""
                showNewGymAlert = true
            } label: {
                Label(String(appLocalized: "New gym"), systemImage: "plus")
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "building.2")
                Text(selectedGym?.name ?? String(appLocalized: "No gym"))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
        }
        .liquidGlassChrome(in: Capsule())
        .accessibilityLabel(String(appLocalized: "Selected gym"))
        .accessibilityValue(selectedGym?.name ?? String(appLocalized: "No gym"))
    }

    private func otherDaysSection(version: PlanVersion) -> some View {
        let cycle = nextPlanContext?.cycle
        let nextDayId = cycle?.nextDay.id
        let others = version.days.filter { $0.id != nextDayId }
        return VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Other days"))
                .font(.headline)
            VStack(spacing: 8) {
                ForEach(others) { day in
                    Button {
                        triggerPlanDay(version: version, day: day)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(day.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(AppFormatting.formatExerciseCount(day.exercises.count))
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                                if let cycle, dynamicTypeSize.isAccessibilitySize {
                                    otherDayState(day, cycle: cycle)
                                }
                            }
                            Spacer()
                            if let cycle, !dynamicTypeSize.isAccessibilitySize {
                                otherDayState(day, cycle: cycle)
                            }
                            Image(systemName: "play.circle")
                                .font(.title3)
                                .foregroundStyle(.tint)
                        }
                        .frame(minHeight: 44)
                        .solidCardStyle(cornerRadius: 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func otherDayState(_ day: TrainingDay, cycle: PlanCycleStatus) -> some View {
        PlanDayStateLabel(state: cycle.state(ofDay: day.id))
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondaryText)
    }

    /// Only shown while something is planned.
    @ViewBuilder
    private var plannedWorkoutsSection: some View {
        let workouts = store.snapshot.plannedWorkouts.upcoming(
            today: CalendarDay(store.now(), calendar: .current)
        )
        if !workouts.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(String(appLocalized: "Planned"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if workouts.count > Self.maxPlannedWorkouts {
                        Button(String(appLocalized: "See all"), action: onOpenPlannedWorkouts)
                            .font(.subheadline.weight(.medium))
                            .frame(minHeight: 44)
                    }
                    Button {
                        editedPlannedWorkout = PlannedWorkout(name: "", createdAt: store.now())
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(String(appLocalized: "Plan workout"))
                }
                VStack(spacing: 8) {
                    ForEach(workouts.prefix(Self.maxPlannedWorkouts)) { workout in
                        PlannedWorkoutRow(workout: workout) {
                            openedPlannedWorkoutId = workout.id
                        }
                        .solidCardStyle(cornerRadius: 12)
                    }
                }
            }
        }
    }

    private var recentSessionsSection: some View {
        let recent = Array(store.snapshot.sessions.sorted { $0.startedAt > $1.startedAt }.prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(String(appLocalized: "Recent sessions"))
                    .font(.headline)
                Spacer()
                if !store.snapshot.sessions.isEmpty {
                    NavigationLink {
                        WorkoutHistoryView(onSelectSession: onSelectSession)
                    } label: {
                        Text(String(appLocalized: "See all"))
                            .font(.subheadline.weight(.medium))
                    }
                }
            }
            if recent.isEmpty {
                Text(String(appLocalized: "Your completed workouts will appear here."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .solidCardStyle(cornerRadius: 12)
            } else {
                VStack(spacing: 8) {
                    ForEach(recent) { session in
                        Button {
                            onSelectSession?(session)
                        } label: {
                            HStack {
                                VStack(
                                    alignment: .leading,
                                    spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 2
                                ) {
                                    Text(store.workoutTitle(for: session))
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(
                                        AppFormatting.formatDate(
                                            session.startedAt,
                                            date: .abbreviated,
                                            time: .shortened
                                        )
                                    )
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                                    if dynamicTypeSize.isAccessibilitySize {
                                        Text(
                                            AppFormatting.formatDuration(
                                                seconds: session.durationSeconds
                                            )
                                        )
                                        .font(.subheadline)
                                        .foregroundStyle(.secondaryText)
                                    }
                                }
                                Spacer()
                                if !dynamicTypeSize.isAccessibilitySize {
                                    Text(
                                        AppFormatting.formatDuration(
                                            seconds: session.durationSeconds
                                        )
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(.secondaryText)
                                }
                                if onSelectSession != nil {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .frame(minHeight: 44)
                            .solidCardStyle(cornerRadius: 12)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                sessionToDelete = session
                            } label: {
                                Label(String(appLocalized: "Delete workout"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            String(appLocalized: "Delete this workout?"),
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Delete workout"), role: .destructive) {
                if let target = sessionToDelete {
                    store.deleteSession(id: target.id)
                }
                sessionToDelete = nil
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {
                sessionToDelete = nil
            }
        } message: {
            Text(String(appLocalized: "This workout will be permanently removed."))
        }
    }

    private func triggerPlanDay(version: PlanVersion, day: TrainingDay) {
        if let onStartPlanDay {
            onStartPlanDay(version, day, store.lastSelectedGymId)
        } else {
            pendingLaunchNotice = String(
                appLocalized: "Active workout logging will be available here."
            )
        }
    }

    private func triggerFreeWorkout() {
        if let onStartFreeWorkout {
            onStartFreeWorkout(store.lastSelectedGymId)
        } else {
            pendingLaunchNotice = String(
                appLocalized: "Active workout logging will be available here."
            )
        }
    }
}

#Preview("Populated") {
    HomeView()
        .environment(GymStore.makePreviewStore(populated: true))
}

#Preview("Empty") {
    HomeView()
        .environment(GymStore.makePreviewStore(populated: false))
}
