import GymCore
import SwiftUI

/// Full workout history list allowing browsing, editing, and deleting logged sessions.
struct WorkoutHistoryView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var onSelectSession: ((WorkoutSession) -> Void)?

    @State private var localEditingSession: WorkoutSession?
    @State private var sessionToDelete: WorkoutSession?

    private var sortedSessions: [WorkoutSession] {
        store.snapshot.sessions.sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
        Group {
            if sortedSessions.isEmpty {
                ContentUnavailableView(
                    String(localized: "No workouts yet"),
                    systemImage: "clock",
                    description: Text(String(localized: "Your completed workouts will appear here."))
                )
            } else {
                List {
                    ForEach(sortedSessions) { session in
                        Button {
                            if let onSelectSession {
                                onSelectSession(session)
                            } else {
                                localEditingSession = session
                            }
                        } label: {
                            sessionRow(session)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                sessionToDelete = session
                            } label: {
                                Label(String(localized: "Delete"), systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                sessionToDelete = session
                            } label: {
                                Label(String(localized: "Delete workout"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(String(localized: "Workout history"))
        .sheet(item: $localEditingSession) { session in
            SessionEditorView(session: session)
        }
        .confirmationDialog(
            String(localized: "Delete this workout?"),
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete workout"), role: .destructive) {
                if let target = sessionToDelete {
                    store.deleteSession(id: target.id)
                }
                sessionToDelete = nil
            }
            Button(String(localized: "Cancel"), role: .cancel) {
                sessionToDelete = nil
            }
        } message: {
            Text(String(localized: "This workout will be permanently removed."))
        }
    }

    private func sessionRow(_ session: WorkoutSession) -> some View {
        let workingSets = session.exercises.flatMap(\.sets).filter { $0.type == .working }.count
        let setSummary = AppFormatting.formatSetCount(workingSets)
        let durationText = AppFormatting.formatDuration(seconds: session.durationSeconds)
        return HStack {
            VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 2) {
                Text(sessionTitle(session))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(sessionMetadata(session))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if dynamicTypeSize.isAccessibilitySize {
                    Text("\(setSummary) · \(durationText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
            if !dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(durationText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text(setSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func sessionMetadata(_ session: WorkoutSession) -> String {
        var parts = [session.startedAt.formatted(date: .abbreviated, time: .shortened)]
        if let gymId = session.gymId,
            let gym = store.snapshot.gyms.first(where: { $0.id == gymId })
        {
            parts.append(gym.name)
        }
        return parts.joined(separator: " · ")
    }

    private func sessionTitle(_ session: WorkoutSession) -> String {
        if session.isFreeWorkout {
            return String(localized: "Free workout")
        }
        if let dayId = session.trainingDayId {
            for plan in store.snapshot.plans {
                for version in plan.versions {
                    if let day = version.days.first(where: { $0.id == dayId }) {
                        return day.name
                    }
                }
            }
        }
        return String(localized: "Workout")
    }
}
