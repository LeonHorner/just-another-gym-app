import GymCore
import SwiftUI

/// Shows the working sets of a muscle group in relation to the group with the most sets, so that the list of
/// muscle volumes can be compared at a glance. The numbers next to it say the same, so VoiceOver skips it.
struct MuscleVolumeBar: View {
    /// From 0 to 1.
    let share: Double

    /// The working sets of `entry` as a share of the most sets of an entry in `entries`.
    nonisolated static func share(of entry: MuscleVolume, in entries: [MuscleVolume]) -> Double {
        share(of: entry.workingSets, in: entries.map(\.workingSets))
    }

    /// `sets` as a share of the most sets in `all`.
    nonisolated static func share(of sets: Double, in all: [Double]) -> Double {
        guard let most = all.max(), most > 0 else { return 0 }
        return min(max(sets / most, 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(.tint)
                // A group with only a few sets still shows a dot.
                .frame(
                    width: share > 0 ? max(proxy.size.width * CGFloat(share), proxy.size.height) : 0
                )
        }
        .frame(height: 8)
        .background(Capsule().fill(Color(.tertiarySystemFill)))
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: 12) {
        MuscleVolumeBar(share: 1)
        MuscleVolumeBar(share: 0.5)
        MuscleVolumeBar(share: 0.02)
        MuscleVolumeBar(share: 0)
    }
    .padding()
}
