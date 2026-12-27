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
                    String(appLocalized: "No workouts yet"),
                    systemImage: "clock",
                    description: Text(
                        String(appLocalized: "Your completed workouts will appear here.")
                    )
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
                            // Without the destructive role the row stays in place until the deletion is confirmed.
                            Button {
                                sessionToDelete = session
                            } label: {
                                Label(String(appLocalized: "Delete"), systemImage: "trash")
                            }
                            .tint(.red)
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                sessionToDelete = session
                            } label: {
                                Label(String(appLocalized: "Delete workout"), systemImage: "trash")
                            }
                        }
                        // On the row, because the dialog points at the view it is attached to.
                        .confirmationDialog(
                            String(appLocalized: "Delete this workout?"),
                            isPresented: Binding(
                                get: { sessionToDelete?.id == session.id },
                                set: { if !$0 { sessionToDelete = nil } }
                            ),
                            titleVisibility: .visible
                        ) {
                            Button(String(appLocalized: "Delete workout"), role: .destructive) {
                                store.deleteSession(id: session.id)
                            }
                            Button(String(appLocalized: "Cancel"), role: .cancel) {}
                        } message: {
                            Text(String(appLocalized: "This workout will be permanently removed."))
                        }
                    }
                }
            }
        }
        .navigationTitle(String(appLocalized: "Workout history"))
        .sheet(item: $localEditingSession) { session in
            NavigationStack {
                SessionEditorView(session: session)
            }
        }
    }

    private func sessionRow(_ session: WorkoutSession) -> some View {
        let workingSets = session.exercises.flatMap(\.sets).filter { $0.type == .working }.count
        let setSummary = AppFormatting.formatSetCount(workingSets)
        let durationText = AppFormatting.formatDuration(seconds: session.durationSeconds)
        return HStack {
            VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 2) {
                Text(store.workoutTitle(for: session))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(sessionMetadata(session))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                if dynamicTypeSize.isAccessibilitySize {
                    Text("\(setSummary) · \(durationText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondaryText)
                        .monospacedDigit()
                }
            }
            Spacer()
            if !dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(durationText)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .monospacedDigit()
                    Text(setSummary)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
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
        var parts = [
            AppFormatting.formatDate(session.startedAt, date: .abbreviated, time: .shortened)
        ]
        if let gymId = session.gymId,
            let gym = store.snapshot.gyms.first(where: { $0.id == gymId })
        {
            parts.append(gym.name)
        }
        return parts.joined(separator: " · ")
    }
}
