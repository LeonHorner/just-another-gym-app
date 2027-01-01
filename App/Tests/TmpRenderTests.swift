import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func scrollViews(in view: UIView) -> [UIScrollView] {
        var result: [UIScrollView] = []
        if let scroll = view as? UIScrollView { result.append(scroll) }
        for subview in view.subviews { result += scrollViews(in: subview) }
        return result
    }

    private func shoot(_ n: Int, dark: Bool = false, toBottom: Bool = false, _ view: some View)
        async throws
    {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))
        if toBottom {
            for _ in 0..<3 {
                let scroll = scrollViews(in: window).max {
                    $0.contentSize.height < $1.contentSize.height
                }
                if let scroll {
                    scroll.contentOffset.y =
                        scroll.contentSize.height - scroll.bounds.height
                        + scroll.adjustedContentInset.bottom
                }
                try await Task.sleep(for: .seconds(1))
            }
        }
        try await Task.sleep(for: .seconds(1))
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
        window.isHidden = true
    }

    private func photo(_ kind: Int) throws -> String {
        let size = kind % 2 == 0 ? CGSize(width: 1600, height: 1200) : CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let colors: [(UIColor, UIColor)] = [
            (.systemGray, .darkGray), (.systemBrown, .black), (.systemTeal, .darkGray),
            (.systemIndigo, .black),
        ]
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(
            withCompressionQuality: 0.9
        ) { context in
            let gradient = CGGradient(
                colorsSpace: nil,
                colors: [colors[kind].0.cgColor, colors[kind].1.cgColor] as CFArray,
                locations: nil
            )!
            context.cgContext.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: 0, y: size.height),
                options: []
            )
            let mid = size.width / 2
            UIColor.black.setFill()
            context.fill(CGRect(x: mid - 380, y: 200, width: 80, height: 850))
            context.fill(CGRect(x: mid - 380, y: 200, width: 600, height: 70))
            UIColor.systemRed.setFill()
            context.fill(CGRect(x: mid - 40, y: 480, width: 110, height: 380))
            context.fill(CGRect(x: mid - 60, y: 800, width: 330, height: 100))
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: mid + 160, y: 330, width: 120, height: 120)).fill()
        }
        return try LocalMediaStorage.save(data: data, fileExtension: "jpg")
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(
            to: ResolvedLanguage(language: .german, preferredLanguages: ["de"])
        )
        defer { AppLocalization.shared.update(to: old) }
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { now }
        )
        let photos = try (0..<4).map(photo)
        let names = ["Bankdrücken", "Brustpresse", "Latzug", "Cable Fly", "Seitheben", "Beinpresse"]
        var variants: [Variant] = []
        for (index, name) in names.enumerated() {
            let exercise = store.saveExercise(
                Exercise(name: name, primaryMuscles: ["Chest"], secondaryMuscles: ["Triceps"])
            )
            let hasPhoto = index != 4
            let file = photos[index % 4]
            variants.append(
                store.saveVariant(
                    Variant(
                        exerciseId: exercise.id,
                        gymAvailability: .allGyms,
                        equipment: "Machine",
                        settings: "Sitz 4",
                        name: "Technogym"
                    ),
                    localMediaFilenames: hasPhoto ? [file, photos[(index + 1) % 4]] : [],
                    mainImage: hasPhoto
                        ? MainImage(
                            filename: file,
                            crop: ImageCrop(zoom: 1.4, centerX: 0.5, centerY: 0.5)
                        ) : nil
                )
            )
        }
        store.saveVariant(
            Variant(exerciseId: variants[1].exerciseId, gymAvailability: .allGyms, equipment: "Cable"),
            localMediaFilenames: [photos[3]],
            mainImage: MainImage(filename: photos[3])
        )
        let day = TrainingDay(
            name: "Push",
            exercises: variants.enumerated().map { index, variant in
                PlanExercise(
                    exerciseId: variant.exerciseId,
                    sets: 3,
                    repRange: .hypertrophy,
                    supersetGroup: index == 2 || index == 3 ? 1 : nil
                )
            }
        )
        let viewModel = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
        for index in viewModel.exercises.indices {
            viewModel.useVariant(
                variants[index],
                forExerciseAt: index,
                includesLoggedSets: true,
                store: store
            )
        }
        for index in viewModel.exercises[0].sets.indices {
            viewModel.exercises[0].sets[index].isCompleted = true
        }
        viewModel.toggleSkip(exerciseIndex: 5)
        viewModel.selectedExerciseIndex = 1
        let exercise = variants[1].exerciseId
        func workout() -> some View {
            ActiveWorkoutView(
                viewModel: viewModel,
                restTimer: RestTimerController(scheduler: FakeNotificationScheduler()),
                onMinimize: {},
                onFinished: { _ in },
                onDiscarded: {}
            )
            .environment(store)
        }
        try await shoot(
            0,
            toBottom: true,
            NavigationStack {
                VariantEditorView(exerciseId: exercise, existingVariant: variants[1])
            }
            .environment(store)
        )
        try await shoot(
            1,
            MainImageCropView(
                mainImage: try #require(store.mainImage(of: variants[1].id))
            ) { _ in }
        )
        try await shoot(
            2,
            NavigationStack { ExerciseDetailView(exerciseId: exercise) }.environment(store)
        )
        try await shoot(3, workout())
        try await shoot(4, dark: true, workout().dynamicTypeSize(.xxxLarge))
        try await shoot(5, DayOverviewSheet(viewModel: viewModel) {}.environment(store))
        try await shoot(
            6,
            ActiveExerciseDetailSheet(viewModel: viewModel, exerciseIndex: 1).environment(store)
        )
    }
}
