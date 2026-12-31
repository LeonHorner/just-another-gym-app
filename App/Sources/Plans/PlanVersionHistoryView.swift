import GymCore
import SwiftUI

/// All versions of a plan, the newest first, each with its changes to the version before it.
struct PlanVersionHistoryView: View {
    @Environment(GymStore.self) private var store
    let plan: Plan
    @State private var expandedVersionIds: Set<UUID> = []

    var body: some View {
        List {
            ForEach(plan.history) { entry in
                Section {
                    if let reason = entry.version.reason, !reason.isEmpty {
                        Text(reason)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                    }
                    changes(entry)
                    wholePlan(entry.version)
                } header: {
                    HStack {
                        Text(String(appLocalized: "Version \(entry.number)"))
                        Spacer()
                        Text(
                            AppFormatting.formatDate(
                                entry.version.createdAt,
                                date: .abbreviated,
                                time: .shortened
                            )
                        )
                    }
                }
            }
        }
        .navigationTitle(String(appLocalized: "Version history"))
    }

    @ViewBuilder
    private func changes(_ entry: PlanHistoryEntry) -> some View {
        if let changes = entry.changes {
            if changes.isEmpty {
                Text(String(appLocalized: "No changes to days or exercises."))
                    .font(.subheadline)
            }
            ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                VStack(alignment: .leading, spacing: 10) {
                    if case .changed(let day) = change {
                        Text(day.name)
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                    }
                    let rows = PlanChangeRow.rows(for: change, exercises: store.snapshot.exercises)
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        PlanChangeRowView(row: row)
                    }
                }
                .padding(.vertical, 4)
            }
        } else {
            Label(String(appLocalized: "Initial version"), systemImage: "flag")
                .font(.subheadline.weight(.medium))
        }
    }

    @ViewBuilder
    private func wholePlan(_ version: PlanVersion) -> some View {
        let isExpanded = expandedVersionIds.contains(version.id)
        ExpandableRowButton(
            title: String(appLocalized: "Show whole plan"),
            summary: version.days.map(\.name).joined(separator: " · "),
            isExpanded: isExpanded,
            titleFont: .subheadline
        ) {
            if isExpanded {
                expandedVersionIds.remove(version.id)
            } else {
                expandedVersionIds.insert(version.id)
            }
        }
        .compactListRow()
        if isExpanded {
            ForEach(version.days) { day in
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.name)
                        .font(.body.weight(.medium))
                    if day.exercises.isEmpty {
                        Text(String(appLocalized: "No exercises in this day."))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    let labels = day.exercises.supersetLabels
                    ForEach(Array(day.exercises.enumerated()), id: \.offset) { index, exercise in
                        Text(exerciseLine(exercise, label: labels[index]))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
        }
    }

    private func exerciseLine(_ exercise: PlanExercise, label: String) -> String {
        let name =
            store.snapshot.exercises.first { $0.id == exercise.exerciseId }?.name
            ?? String(appLocalized: "Exercise")
        let summary = AppFormatting.formatPlanExercise(
            exercise,
            exercises: store.snapshot.exercises
        )
        return "\(label). \(name) · \(summary)"
    }
}

/// One change of a version in words, for example "Changed", "Lat pulldown", "Sets: 3 → 4".
struct PlanChangeRow: Equatable {
    enum Kind: Equatable {
        case added, addedDay, removed, replaced, changed, moved, renamed, supersets
    }

    let kind: Kind
    let title: String
    var details: [String] = []

    static func rows(for diff: PlanDayDiff, exercises: [Exercise]) -> [PlanChangeRow] {
        func name(_ id: UUID) -> String {
            exercises.first { $0.id == id }?.name ?? String(appLocalized: "Exercise")
        }
        switch diff {
        case .added(let day):
            return [
                PlanChangeRow(
                    kind: .addedDay,
                    title: day.name,
                    details: [AppFormatting.formatDaySummary(day.exercises)]
                )
            ]
        case .removed(let day):
            return [
                PlanChangeRow(
                    kind: .removed,
                    title: day.name,
                    details: [AppFormatting.formatDaySummary(day.exercises)]
                )
            ]
        case .changed(let day):
            var rows: [PlanChangeRow] = []
            if let oldName = day.oldName {
                rows.append(PlanChangeRow(kind: .renamed, title: "\(oldName) → \(day.name)"))
            }
            if let move = day.move {
                rows.append(PlanChangeRow(kind: .moved, title: day.name, details: [text(move)]))
            }
            rows += day.exercises.map { change in
                switch change {
                case .added(let exercise):
                    PlanChangeRow(
                        kind: .added,
                        title: name(exercise.exerciseId),
                        details: [AppFormatting.formatPlanExercise(exercise, exercises: exercises)]
                    )
                case .removed(let exercise):
                    PlanChangeRow(
                        kind: .removed,
                        title: name(exercise.exerciseId),
                        details: [AppFormatting.formatPlanExercise(exercise, exercises: exercises)]
                    )
                case .changed(let id, let replacedId, let fields, let move):
                    PlanChangeRow(
                        kind: replacedId != nil ? .replaced : fields.isEmpty ? .moved : .changed,
                        title: replacedId.map { "\(name($0)) → \(name(id))" } ?? name(id),
                        details: fields.map(text) + (move.map { [text($0)] } ?? [])
                    )
                }
            }
            if let supersets = day.supersets {
                rows.append(
                    PlanChangeRow(
                        kind: .supersets,
                        title: supersets.isEmpty
                            ? String(appLocalized: "Supersets split")
                            : supersets.map { $0.map(name).joined(separator: " + ") }
                                .joined(separator: "\n")
                    )
                )
            }
            return rows
        }
    }

    private static func text(_ move: PlanMove) -> String {
        String(appLocalized: "Position: \(move.old) → \(move.new)")
    }

    private static func text(_ field: PlanFieldChange) -> String {
        let none = String(appLocalized: "none")
        switch field {
        case .workingSets(let old, let new):
            return String(appLocalized: "Sets: \(old) → \(new)")
        case .warmUpSets(let old, let new):
            return String(appLocalized: "Warm-up sets: \(old) → \(new)")
        case .repRange(let old, let new):
            let old = AppFormatting.formatRepRange(old)
            let new = AppFormatting.formatRepRange(new)
            return String(appLocalized: "Reps: \(old) → \(new)")
        case .rest(let old, let new):
            let inherited = String(appLocalized: "Default")
            let old = old.map { "\($0) s" } ?? inherited
            let new = new.map { "\($0) s" } ?? inherited
            return String(appLocalized: "Rest: \(old) → \(new)")
        case .note(let old, let new):
            return String(appLocalized: "Note: \(old ?? none) → \(new ?? none)")
        }
    }
}

private struct PlanChangeRowView: View {
    @Environment(\.colorScheme) private var colorScheme
    let row: PlanChangeRow

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    // Red is too light for small text.
                    .foregroundStyle(row.kind == .removed ? .primary : color)
                Text(row.title)
                    .font(.subheadline.weight(.medium))
                ForEach(row.details, id: \.self) { detail in
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            // VoiceOver would read the arrow as "right arrow".
            ([label, row.title] + row.details).joined(separator: ", ")
                .replacingOccurrences(of: "→", with: String(appLocalized: "changes to"))
        )
    }

    private var label: String {
        switch row.kind {
        case .added: String(appLocalized: "New")
        case .addedDay: String(appLocalized: "New day")
        case .removed: String(appLocalized: "Removed")
        case .replaced: String(appLocalized: "Replaced")
        case .changed: String(appLocalized: "Changed")
        case .moved: String(appLocalized: "Moved")
        case .renamed: String(appLocalized: "Renamed")
        case .supersets: String(appLocalized: "Supersets")
        }
    }

    private var symbol: String {
        switch row.kind {
        case .added, .addedDay: "plus.circle"
        case .removed: "minus.circle"
        case .replaced: "arrow.left.arrow.right"
        case .changed, .renamed: "pencil"
        case .moved: "arrow.up.arrow.down"
        case .supersets: "link"
        }
    }

    private var color: Color {
        switch row.kind {
        case .added, .addedDay: AppTheme.completedAccentText(for: colorScheme)
        case .removed: Color.red
        case .replaced, .changed, .renamed: Color.accentColor
        case .moved, .supersets: Color.secondaryText
        }
    }
}
