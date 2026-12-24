import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Muscle volume bars")
struct MuscleVolumeBarTests {
    private func volume(of muscle: String, sets: Double) -> MuscleVolume {
        MuscleVolume(muscle: muscle, workingSets: sets, tonnage: sets * 100)
    }

    @Test(
        "the bar of a muscle group shows its sets as a share of the most sets",
        arguments: [
            (9.0, 1.0),
            (4.5, 0.5),
            (0.0, 0.0),
        ]
    )
    func shareOfMostSets(sets: Double, expected: Double) {
        let entries = [volume(of: "Quads", sets: 9), volume(of: "Back", sets: sets)]

        #expect(MuscleVolumeBar.share(of: entries[1], in: entries) == expected)
    }

    @Test("every bar is empty when no muscle group has sets")
    func emptyWithoutSets() {
        let entries = [volume(of: "Quads", sets: 0), volume(of: "Back", sets: 0)]

        #expect(MuscleVolumeBar.share(of: entries[0], in: entries) == 0)
    }
}
