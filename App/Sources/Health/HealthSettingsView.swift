import GymCore
import SwiftUI

/// Switches for Apple Health. Each one asks only for the permission it needs; the two for the body weight
/// share one question.
struct HealthSettingsView: View {
    @Environment(GymStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.tracksBodyWeight) private var tracksBodyWeight
    let health: HealthSync
    /// Stays set while the question disappears, so that its texts do not change.
    @State private var featureToTurnOff = HealthFeature.workouts
    @State private var asksAboutRecords = false

    var body: some View {
        Form {
            if let problem = health.problem {
                Section {
                    problemRow(problem)
                }
            }

            Section {
                featureToggle(
                    .workouts,
                    title: String(appLocalized: "Write workouts"),
                    hint: String(appLocalized: "Strength training with start, duration and title")
                )
                if tracksBodyWeight && health.enabled.contains(.workouts) {
                    featureToggle(
                        .calories,
                        title: String(appLocalized: "Include estimated calories"),
                        hint: store.snapshot.bodyWeights.isEmpty
                            ? String(
                                appLocalized:
                                    "Log your body weight first. Without it nothing can be estimated."
                            )
                            : String(
                                appLocalized:
                                    "Estimated from duration, sets and body weight, not measured"
                            )
                    )
                }
            } header: {
                Text(String(appLocalized: "Workouts"))
            } footer: {
                Text(
                    String(
                        appLocalized:
                            "Everything stays on your device. New workouts and weights are written, older ones are not added."
                    )
                )
            }

            if tracksBodyWeight {
                Section {
                    featureToggle(
                        .readBodyWeight,
                        title: String(appLocalized: "Read from Apple Health")
                    )
                    featureToggle(
                        .writeBodyWeight,
                        title: String(appLocalized: "Write to Apple Health")
                    )
                } header: {
                    Text(String(appLocalized: "Body weight"))
                } footer: {
                    if health.enabled.contains(.readBodyWeight) {
                        Text(
                            String(
                                appLocalized:
                                    "Apple Health does not tell apps whether reading is allowed. If no weights appear, check the access in the Health app."
                            )
                        )
                    }
                }
            }
        }
        .navigationTitle(String(appLocalized: "Apple Health"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(questionTitle, isPresented: $asksAboutRecords) {
            Button(String(appLocalized: "Keep in Apple Health")) {
                health.turnOff(featureToTurnOff)
            }
            Button(String(appLocalized: "Delete from Apple Health"), role: .destructive) {
                health.turnOff(featureToTurnOff, deletingRecords: true)
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            Text(question)
        }
    }

    private var questionTitle: String {
        switch featureToTurnOff {
        case .calories: String(appLocalized: "Stop including calories?")
        case .writeBodyWeight: String(appLocalized: "Stop writing body weight?")
        case .workouts, .readBodyWeight: String(appLocalized: "Stop writing workouts?")
        }
    }

    private var question: String {
        switch featureToTurnOff {
        case .calories:
            String(
                appLocalized:
                    "What should happen to the calories this app wrote to Apple Health? The workouts stay there."
            )
        case .writeBodyWeight:
            String(
                appLocalized:
                    "What should happen to the weights this app wrote to Apple Health? Your entries in the app stay."
            )
        case .workouts, .readBodyWeight:
            String(
                appLocalized:
                    "What should happen to the workouts this app wrote to Apple Health? Your workouts in the app stay."
            )
        }
    }

    private func featureToggle(_ feature: HealthFeature, title: String, hint: String? = nil)
        -> some View
    {
        Toggle(
            isOn: Binding(
                get: { health.enabled.contains(feature) },
                set: { isOn in
                    if isOn {
                        Task { await health.turnOn(feature) }
                    } else if health.hasRecords(of: feature) {
                        featureToTurnOff = feature
                        asksAboutRecords = true
                    } else {
                        health.turnOff(feature)
                    }
                }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let hint {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
    }

    private func problemRow(_ problem: HealthProblem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(message(problem))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            if problem == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Button(String(appLocalized: "Open Settings")) { openURL(url) }
            }
        }
    }

    private func message(_ problem: HealthProblem) -> String {
        switch problem {
        case .unavailable:
            return String(
                appLocalized:
                    "Apple Health is not available. The app was probably signed without the Health permission when it was installed. Workouts and body weights still work."
            )
        case .denied:
            return String(
                appLocalized:
                    "Access is missing. Allow it in the iPhone settings under Health, Data Access & Devices."
            )
        case .failed:
            return String(
                appLocalized:
                    "Apple Health did not respond as expected. The app tries again the next time you open it."
            )
        }
    }
}
