import GymCore
import SwiftUI

/// Offline AI exchange sheet using native `ShareLink` for export and native `PasteButton`
/// plus strict `AIPlanProposalValidator` diff confirmation for import (zero API calls).
struct AIExchangeSheet: View {
    @Environment(GymStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Plan to adapt, or nil to create a new one.
    let plan: Plan?

    @State private var userRequest = ""
    @State private var pastedJSON = ""
    @State private var validationError: String?
    @State private var validatedProposal: AIPlanProposal?
    @State private var computedDiff: AIPlanDiff?

    private var exportText: String {
        AIExporter.buildExportText(
            snapshot: store.snapshot,
            activePlan: plan,
            now: store.now(),
            historyWeeks: 8,
            userRequest: userRequest.isEmpty ? nil : userRequest
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        String(
                            appLocalized:
                                "Share your plan and recent history with any AI assistant you choose. The app never sends data automatically."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    LabeledTextField(
                        title: String(appLocalized: "Request for AI (optional)"),
                        placeholder: String(appLocalized: "e.g., focus on upper back"),
                        text: $userRequest,
                        axis: .vertical,
                        lineLimit: 2...4
                    )
                    ShareLink(
                        item: exportText,
                        subject: Text(String(appLocalized: "Training plan review request"))
                    ) {
                        Label(
                            String(appLocalized: "Export for AI"),
                            systemImage: "square.and.arrow.up"
                        )
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                } header: {
                    Text(String(appLocalized: "1. Export"))
                }

                Section {
                    HStack {
                        PasteButton(payloadType: String.self) { items in
                            if let first = items.first {
                                pastedJSON = first
                                validatePastedProposal()
                            }
                        }
                        Spacer()
                        Button(String(appLocalized: "Validate")) {
                            validatePastedProposal()
                        }
                        .disabled(
                            pastedJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }

                    TextEditor(text: $pastedJSON)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 110)

                    if let validationError {
                        Label(validationError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text(String(appLocalized: "2. Import proposal JSON"))
                }

                if let diff = computedDiff, let proposal = validatedProposal {
                    Section {
                        Text(diff.summary)
                            .font(.subheadline.weight(.medium))

                        ForEach(diff.days) { day in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(day.name)
                                    .font(.headline)
                                ForEach(day.changes) { change in
                                    changeRow(change)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        Button {
                            applyProposal(proposal)
                        } label: {
                            Label(
                                String(appLocalized: "Apply as new plan version"),
                                systemImage: "checkmark.circle.fill"
                            )
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)

                        Button(String(appLocalized: "Discard proposal"), role: .destructive) {
                            validatedProposal = nil
                            computedDiff = nil
                        }
                    } header: {
                        Text(String(appLocalized: "Diff preview"))
                    }
                }
            }
            .dismissibleKeyboard()
            .navigationTitle(
                plan == nil
                    ? String(appLocalized: "Create with AI") : String(appLocalized: "Adapt with AI")
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Close")) { dismiss() }
                }
            }
        }
    }

    private func changeRow(_ change: AIPlanExerciseChange) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(badgeText(change.kind))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(badgeColor(change.kind))
                Text(change.exerciseName)
                    .font(.subheadline.weight(.medium))
            }
            if let oldSummary = change.oldSummary, let newSummary = change.newSummary,
                oldSummary != newSummary
            {
                Text("\(oldSummary) → \(newSummary)")
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            } else if let newSummary = change.newSummary {
                Text(newSummary)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            } else if let oldSummary = change.oldSummary {
                Text(oldSummary)
                    .font(.caption)
                    .strikethrough()
                    .foregroundStyle(.secondaryText)
            }
            if let reason = change.reason, !reason.isEmpty {
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.secondaryText)
            }
        }
    }

    private func badgeText(_ kind: AIPlanChangeKind) -> String {
        switch kind {
        case .added: return String(appLocalized: "ADD")
        case .removed: return String(appLocalized: "REMOVE")
        case .modified: return String(appLocalized: "EDIT")
        case .reordered: return String(appLocalized: "MOVE")
        case .unchanged: return String(appLocalized: "KEEP")
        }
    }

    private func badgeColor(_ kind: AIPlanChangeKind) -> Color {
        switch kind {
        case .added: return .green
        case .removed: return .red
        case .modified: return .orange
        case .reordered: return .blue
        case .unchanged: return .secondaryText
        }
    }

    private func validatePastedProposal() {
        do {
            let proposal = try AIPlanProposalValidator.parseAndValidate(pastedJSON)
            validatedProposal = proposal
            computedDiff = AIPlanProposalValidator.diff(
                proposal: proposal,
                against: plan?.latestVersion,
                exercises: store.snapshot.exercises
            )
            validationError = nil
        } catch {
            validatedProposal = nil
            computedDiff = nil
            validationError = error.localizedDescription
        }
    }

    private func applyProposal(_ proposal: AIPlanProposal) {
        let applied = AIPlanProposalValidator.apply(
            proposal: proposal,
            to: plan?.latestVersion,
            existingExercises: store.snapshot.exercises,
            createdAt: store.now()
        )
        for ex in applied.newExercises {
            store.saveExercise(ex)
        }
        if let plan {
            store.appendPlanVersion(applied.planVersion, toPlan: plan.id)
        } else {
            let created = store.createPlan(
                name: String(appLocalized: "AI-assisted plan"),
                initialVersion: applied.planVersion
            )
            store.setActivePlan(created.id)
        }
        dismiss()
    }
}
