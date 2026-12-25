import SwiftUI

/// Copies that are handed to the share sheet.
private struct SharedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// Shown instead of the tabs while the stored data cannot be opened. It says what happened and offers the ways
/// out. None of them deletes the data.
struct DataRecoveryView: View {
    let details: String
    let copiesOfDataFiles: () throws -> [URL]
    /// Returns whether the data is open, as `startWithEmptyData` does.
    let retry: () -> Bool
    let startWithEmptyData: () -> Bool

    @State private var sharedFiles: SharedFiles?
    @State private var problem: String?
    @State private var asksToStartEmpty = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                Text(String(appLocalized: "Your data could not be read"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(
                    String(
                        appLocalized:
                            "The app found your saved data but cannot read it. Nothing was changed or deleted. Keep a copy of the data files outside the app, because deleting the app deletes them too. An update of the app may be able to read the data again."
                    )
                )
                Text(String(appLocalized: "Details: \(details)"))
                    .font(.footnote)
                    .textSelection(.enabled)

                VStack(spacing: 12) {
                    Button {
                        if !retry() {
                            problem = String(appLocalized: "The data still cannot be read.")
                        }
                    } label: {
                        Text(String(appLocalized: "Try again"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        shareCopies()
                    } label: {
                        Text(String(appLocalized: "Share a copy of the data files"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        asksToStartEmpty = true
                    } label: {
                        Text(String(appLocalized: "Start with empty data"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .sheet(item: $sharedFiles) { files in
            FileShareSheet(urls: files.urls) { _ in
                sharedFiles = nil
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            String(appLocalized: "Start with empty data?"),
            isPresented: $asksToStartEmpty,
            titleVisibility: .visible
        ) {
            Button(String(appLocalized: "Start empty"), role: .destructive) {
                if !startWithEmptyData() {
                    problem = String(appLocalized: "The app could not start with empty data.")
                }
            }
            Button(String(appLocalized: "Cancel"), role: .cancel) {}
        } message: {
            Text(
                String(
                    appLocalized:
                        "The app starts without your workouts, plans, exercises, gyms and body weights. The unreadable data files stay on this device, but the app no longer uses them. Share a copy first if you want to keep them outside the app."
                )
            )
        }
        .alert(
            String(appLocalized: "Something went wrong"),
            isPresented: Binding(
                get: { problem != nil },
                set: { if !$0 { problem = nil } }
            )
        ) {
            Button(String(appLocalized: "OK"), role: .cancel) { problem = nil }
        } message: {
            Text(problem ?? "")
        }
    }

    private func shareCopies() {
        do {
            sharedFiles = SharedFiles(urls: try copiesOfDataFiles())
        } catch {
            problem = String(appLocalized: "The copy could not be created.")
        }
    }
}

#Preview {
    DataRecoveryView(
        details: "The file is not a database.",
        copiesOfDataFiles: { [] },
        retry: { false },
        startWithEmptyData: { false }
    )
}
