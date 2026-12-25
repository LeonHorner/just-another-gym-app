import GymCore
import SwiftUI

/// Setup and execution of a variant. A part without text is left out.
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
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(text)
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    List {
        ExerciseInstructionsView(
            instructions: ExerciseInstructions(
                setup: LocalizedCopy(en: "Set the seat.", de: "Stell den Sitz ein."),
                execution: LocalizedCopy(
                    en: "Press the handles forward.",
                    de: "Drück die Griffe nach vorne."
                )
            )
        )
    }
}
