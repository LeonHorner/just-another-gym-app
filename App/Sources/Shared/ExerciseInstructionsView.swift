import GymCore
import SwiftUI

/// Setup and execution of a variant in numbered steps. A part without text is left out.
struct ExerciseInstructionsView: View {
    let instructions: ExerciseInstructions

    var body: some View {
        let german = AppFormatting.currentLanguageIsGerman()
        VStack(alignment: .leading, spacing: 12) {
            block(
                title: String(appLocalized: "Setup"),
                text: instructions.setup.text(german: german)
            )
            block(
                title: String(appLocalized: "Execution"),
                text: instructions.execution.text(german: german)
            )
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func block(title: String, text: String) -> some View {
        let steps = ExerciseInstructions.steps(in: text)
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if steps.count > 1 {
                            Text(verbatim: "\(index + 1).")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.tint)
                        }
                        Text(step)
                            .font(.subheadline)
                            // Otherwise a list row can cut off the second line of a step.
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    List {
        ExerciseInstructionsView(
            instructions: ExerciseInstructions(
                setup: LocalizedCopy(
                    en: "Set the seat. Sit down.",
                    de: "Stell den Sitz ein. Setz dich hin."
                ),
                execution: LocalizedCopy(
                    en: "Press the handles forward.",
                    de: "Drück die Griffe nach vorne."
                )
            )
        )
    }
}
