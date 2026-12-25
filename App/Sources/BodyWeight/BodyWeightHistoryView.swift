import GymCore
import SwiftUI

/// Chart and list of all body weight entries. Tapping one changes it, swiping deletes it.
struct BodyWeightHistoryView: View {
    @Environment(GymStore.self) private var store

    @State private var period: BodyWeightPeriod = .twelveWeeks
    @State private var editedEntry: BodyWeightEntry?
    @State private var entryToDelete: BodyWeightEntry?
    @State private var isAdding = false

    private var entries: [BodyWeightEntry] {
        store.snapshot.bodyWeights.sorted { $0.measuredAt > $1.measuredAt }
    }

    var body: some View {
        Group {
            if let latest = entries.first {
                List {
                    Section {
                        development(latest)
                    }
                    Section {
                        ForEach(entries) { entry in
                            row(entry)
                        }
                    } header: {
                        Text(String(appLocalized: "Entries"))
                    } footer: {
                        Text(String(appLocalized: "Tap to edit, swipe left to delete."))
                    }
                }
            } else {
                ContentUnavailableView {
                    Label(String(appLocalized: "No body weight yet"), systemImage: "scalemass")
                } description: {
                    Text(String(appLocalized: "Log your weight to see how it develops."))
                } actions: {
                    Button(String(appLocalized: "Log weight")) { isAdding = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(String(appLocalized: "Body weight"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isAdding = true
                } label: {
                    Label(String(appLocalized: "Log weight"), systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            BodyWeightEditorSheet(entry: nil, store: store)
        }
        .sheet(item: $editedEntry) { entry in
            BodyWeightEditorSheet(entry: entry, store: store)
        }
        .alert(
            String(appLocalized: "Delete entry"),
            isPresented: Binding(
                get: { entryToDelete != nil },
                set: { if !$0 { entryToDelete = nil } }
            ),
            presenting: entryToDelete
        ) { entry in
            Button(String(appLocalized: "Delete"), role: .destructive) {
                store.deleteBodyWeight(id: entry.id)
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: { entry in
            let day = AppFormatting.formatDate(entry.measuredAt, date: .abbreviated, time: .omitted)
            Text(String(appLocalized: "The body weight of \(day) is removed."))
        }
    }

    private func development(_ latest: BodyWeightEntry) -> some View {
        let now = store.now()
        let shown = BodyWeightLog.entries(entries, in: period, now: now)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppFormatting.formatWeight(latest.weight, unit: store.weightUnit))
                    .font(.title.bold())
                if let change = BodyWeightLog.change(in: entries, period: period, now: now) {
                    Text(
                        AppFormatting.formatWeightChange(change, in: period, unit: store.weightUnit)
                    )
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                }
            }
            Picker(String(appLocalized: "Period"), selection: $period) {
                Text(String(appLocalized: "4 Weeks")).tag(BodyWeightPeriod.fourWeeks)
                Text(String(appLocalized: "12 Weeks")).tag(BodyWeightPeriod.twelveWeeks)
                Text(String(appLocalized: "All")).tag(BodyWeightPeriod.all)
            }
            .pickerStyle(.segmented)
            if shown.isEmpty {
                Text(String(appLocalized: "No entries in this period."))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            } else {
                BodyWeightChart(entries: shown, unit: store.weightUnit)
                    .frame(height: 190)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(chartDescription(shown))
            }
        }
        .padding(.vertical, 4)
    }

    private func row(_ entry: BodyWeightEntry) -> some View {
        Button {
            editedEntry = entry
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        AppFormatting.formatDate(
                            entry.measuredAt,
                            date: .abbreviated,
                            time: .omitted
                        )
                    )
                    Text(caption(entry))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer()
                Text(AppFormatting.formatWeight(entry.weight, unit: store.weightUnit))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            // Without the destructive role, which removes the row before the question is answered.
            Button(String(appLocalized: "Delete")) {
                entryToDelete = entry
            }
            .tint(.red)
        }
    }

    private func caption(_ entry: BodyWeightEntry) -> String {
        let time = AppFormatting.formatDate(entry.measuredAt, date: .omitted, time: .shortened)
        return entry.source == .health
            ? "\(time) · \(String(appLocalized: "from Apple Health"))" : time
    }

    private func chartDescription(_ shown: [BodyWeightEntry]) -> String {
        let weights = shown.map(\.weight)
        let lowest = AppFormatting.formatWeight(weights.min(), unit: store.weightUnit)
        let highest = AppFormatting.formatWeight(weights.max(), unit: store.weightUnit)
        return String(
            appLocalized:
                "Body weight chart with \(shown.count) entries, from \(lowest) to \(highest)"
        )
    }
}
