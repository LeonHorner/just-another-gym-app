import CoreGraphics
import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("LargeText")
struct LargeTextTests {
    // MARK: - Check-off box

    @Test(
        "The checkmark stays inside its box at every text size",
        arguments: DynamicTypeSize.allCases,
        [44, 56] as [CGFloat]
    )
    func checkmarkInsideBox(textSize: DynamicTypeSize, maxSize: CGFloat) throws {
        for isCompleted in [true, false] {
            let (box, checkmark) = try renderBadge(
                isCompleted: isCompleted,
                textSize: textSize,
                maxSize: maxSize
            )

            #expect(box.width <= maxSize)
            #expect(box.insetBy(dx: 4, dy: 4).contains(checkmark))
        }
    }

    @Test("The box keeps its size at the default text size and grows with large text")
    func boxSize() throws {
        let standard = try renderBadge(isCompleted: true, textSize: .large, maxSize: 56).box
        let largest = try renderBadge(isCompleted: true, textSize: .accessibility5, maxSize: 56).box

        #expect(standard.size == CGSize(width: 34, height: 34))
        #expect(largest.size == CGSize(width: 56, height: 56))
    }

    /// Frames of the colored box and the white checkmark, measured in the drawn picture.
    private func renderBadge(
        isCompleted: Bool,
        textSize: DynamicTypeSize,
        maxSize: CGFloat
    ) throws -> (box: CGRect, checkmark: CGRect) {
        let badge = SetCheckOffBadge(isCompleted: isCompleted, isNext: true, maxSize: maxSize)
            .frame(width: 120, height: 120)
            .background(Color.black)
            .dynamicTypeSize(textSize)
        let image = try #require(ImageRenderer(content: badge).cgImage)
        let side = 120
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let context = try #require(
            CGContext(
                data: &pixels,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        var box = CGRect.null
        var checkmark = CGRect.null
        for y in 0..<side {
            for x in 0..<side {
                let offset = (y * side + x) * 4
                let channels = pixels[offset..<offset + 3]
                let pixel = CGRect(x: x, y: y, width: 1, height: 1)
                if channels.allSatisfy({ $0 > 200 }) {
                    checkmark = checkmark.union(pixel)
                } else if channels.contains(where: { $0 > 100 }) {
                    box = box.union(pixel)
                }
            }
        }
        return (box, checkmark)
    }

    // MARK: - Minimized workout

    /// Height that the system gives the content above the tab bar at every text size.
    private static let accessoryHeight: CGFloat = 48

    private enum Rest: CaseIterable {
        case none
        case running
        case finished
    }

    @Test(
        "The minimized workout fits into the bar at every text size",
        arguments: DynamicTypeSize.allCases
    )
    func minimizedWorkoutFits(textSize: DynamicTypeSize) throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        let viewModel = ActiveWorkoutViewModel.startFreeWorkout(gymId: nil, store: store)

        for rest in Rest.allCases {
            let accessory = MinimizedWorkoutAccessoryView(
                vm: viewModel,
                restTimer: makeRestTimer(rest),
                subtitle: "Main Gym · Incline Dumbbell Bench Press",
                onOpen: {}
            )
            .dynamicTypeSize(textSize)

            let size = UIHostingController(rootView: accessory)
                .sizeThatFits(in: CGSize(width: 340, height: Self.accessoryHeight))

            #expect(size.height <= Self.accessoryHeight, "rest: \(rest)")
        }
    }

    private func makeRestTimer(_ rest: Rest) -> RestTimerController {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let timer = RestTimerController(now: { now }, scheduler: FakeNotificationScheduler())
        let context = RestTimerContext(
            exerciseName: "Bench Press",
            setLabel: "Set 1",
            targetSummary: "60 × 10"
        )
        let state: RestTimerState =
            switch rest {
            case .none: .idle
            case .running:
                .running(context: context, endDate: now.addingTimeInterval(600), totalSeconds: 600)
            case .finished: .finished(context: context)
            }
        timer.restorePersistedState(state, sessionId: UUID())
        return timer
    }
}
