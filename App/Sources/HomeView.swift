import SwiftUI

/// Placeholder home screen until the first training feature exists.
struct HomeView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No training plan yet",
                systemImage: "dumbbell",
                description: Text("Create a plan or import your history to get started.")
            )
            .navigationTitle("Just Another Gym App")
        }
    }
}

#Preview {
    HomeView()
}
