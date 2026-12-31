import GymCore
import SwiftUI

/// The trained muscles on a figure from both sides, with their names below or, if compact, beside it.
struct TrainedMusclesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let exercise: Exercise
    var isCompact = false

    var body: some View {
        // Large text needs the whole width.
        let isBeside = isCompact && !dynamicTypeSize.isAccessibilitySize
        let layout =
            isBeside
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        layout {
            MuscleFigures(
                primary: Set(exercise.primaryMuscles),
                secondary: Set(exercise.secondaryMuscles)
            )
            .frame(maxWidth: isBeside ? 180 : .infinity)
            VStack(alignment: .leading, spacing: 10) {
                names(
                    String(appLocalized: "Primary muscles"),
                    muscles: exercise.primaryMuscles,
                    color: .accentColor
                )
                names(
                    String(appLocalized: "Secondary muscles"),
                    muscles: exercise.secondaryMuscles,
                    color: AppTheme.secondaryMuscle(for: colorScheme)
                )
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func names(_ title: String, muscles: [String], color: Color) -> some View {
        if !muscles.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                MuscleSwatch(color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(AppFormatting.localizedMusclesJoined(muscles))
                        .font(.subheadline)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The color of a kind of muscle, next to its name.
struct MuscleSwatch: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(color)
            .frame(width: 12, height: 12)
    }
}

/// The body from the front and the back with the trained muscles in color. VoiceOver skips it, so the muscles must
/// also be named next to it.
struct MuscleFigures: View {
    @Environment(\.colorScheme) private var colorScheme
    let primary: Set<String>
    let secondary: Set<String>
    /// Without captions, for use as an icon.
    var isThumbnail = false

    var body: some View {
        if let map = MuscleMap.bundled {
            HStack(spacing: isThumbnail ? 4 : 8) {
                figure(.front, title: String(appLocalized: "Front view"), map: map)
                figure(.back, title: String(appLocalized: "Back view"), map: map)
            }
            .accessibilityHidden(true)
        }
    }

    private func figure(_ side: MuscleOutlines.Side, title: String, map: MuscleMap) -> some View {
        let size = CGSize(width: map.width, height: map.height)
        let outlines = MuscleOutlines.outlines(of: side)
        return VStack(spacing: 4) {
            ZStack {
                ScaledOutline(outline: outlines.body, size: size)
                    .fill(AppTheme.figure(for: colorScheme))
                ForEach(outlines.muscles, id: \.name) { muscle in
                    ScaledOutline(outline: muscle.outline, size: size)
                        .fill(color(of: muscle.name))
                }
            }
            .aspectRatio(size, contentMode: .fit)
            if !isThumbnail {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
        }
        .frame(maxWidth: isThumbnail ? nil : 160)
    }

    private func color(of muscle: String) -> Color {
        if primary.contains(muscle) { return .accentColor }
        return secondary.contains(muscle)
            ? AppTheme.secondaryMuscle(for: colorScheme) : AppTheme.idleMuscle(for: colorScheme)
    }
}

extension MuscleFigures {
    init(muscles: [PlannedMuscle], isThumbnail: Bool = false) {
        self.init(
            primary: Set(muscles.filter(\.isPrimary).map(\.muscle)),
            secondary: Set(muscles.filter { !$0.isPrimary }.map(\.muscle)),
            isThumbnail: isThumbnail
        )
    }
}

/// The outlines of the muscle map as paths, read once.
private enum MuscleOutlines {
    enum Side { case front, back }

    struct Outlines {
        let body: Path
        let muscles: [(name: String, outline: Path)]
    }

    static func outlines(of side: Side) -> Outlines {
        side == .front ? front : back
    }

    private static let front = read(MuscleMap.bundled?.front)
    private static let back = read(MuscleMap.bundled?.back)

    private static func read(_ side: MuscleMap.Side?) -> Outlines {
        Outlines(
            body: path(side?.body ?? ""),
            muscles: (side?.muscles ?? [:]).sorted { $0.key < $1.key }
                .map { (name: $0.key, outline: path($0.value)) }
        )
    }

    private static func path(_ text: String) -> Path {
        var path = Path()
        for segment in MuscleMap.segments(of: text) ?? [] {
            switch segment {
            case .move(let x, let y):
                path.move(to: CGPoint(x: x, y: y))
            case .curve(let controlX, let controlY, let x, let y):
                path.addQuadCurve(
                    to: CGPoint(x: x, y: y),
                    control: CGPoint(x: controlX, y: controlY)
                )
            case .close:
                path.closeSubpath()
            }
        }
        return path
    }
}

/// Fits an outline drawn in `size` into the available space.
private struct ScaledOutline: Shape {
    let outline: Path
    let size: CGSize

    func path(in rect: CGRect) -> Path {
        outline.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / size.width, y: rect.height / size.height)
        )
    }
}

#Preview {
    List {
        TrainedMusclesView(
            exercise: Exercise(
                name: "Lat Pulldown",
                primaryMuscles: ["Back"],
                secondaryMuscles: ["Biceps", "Rear Delts"],
                description: "Pull to the chest."
            )
        )
    }
}
