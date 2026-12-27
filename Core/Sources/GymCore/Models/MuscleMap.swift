import Foundation

/// The figure that shows the trained muscles, defined by `spec/muscle-map.json`.
public struct MuscleMap: Decodable, Sendable, Equatable {
    /// One side of the body. Outlines are SVG paths in the coordinates of the map.
    public struct Side: Decodable, Sendable, Equatable {
        public let body: String
        /// Outlines by the stored English name of the muscle group.
        public let muscles: [String: String]
    }

    /// A part of an outline. The drawing only uses these three SVG commands.
    public enum Segment: Sendable, Equatable {
        case move(x: Double, y: Double)
        case curve(controlX: Double, controlY: Double, x: Double, y: Double)
        case close
    }

    public let width: Double
    public let height: Double
    public let front: Side
    public let back: Side

    public init(jsonData: Data) throws {
        self = try JSONDecoder().decode(MuscleMap.self, from: jsonData)
    }

    /// Reads an SVG path of absolute `M`, `Q` and `Z` commands. Nil if it holds anything else.
    public static func segments(of path: String) -> [Segment]? {
        var segments: [Segment] = []
        var rest = Substring(path)
        while let command = rest.popFirst() {
            let end = rest.firstIndex(where: \.isLetter) ?? rest.endIndex
            let texts = rest[..<end].split(separator: " ")
            let numbers = texts.compactMap { Double($0) }
            guard numbers.count == texts.count else { return nil }
            rest = rest[end...]
            switch (command, numbers.count) {
            case ("M", 2): segments.append(.move(x: numbers[0], y: numbers[1]))
            case ("Q", 4) where !segments.isEmpty:
                segments.append(
                    .curve(
                        controlX: numbers[0],
                        controlY: numbers[1],
                        x: numbers[2],
                        y: numbers[3]
                    )
                )
            case ("Z", 0) where !segments.isEmpty: segments.append(.close)
            default: return nil
            }
        }
        return segments.isEmpty ? nil : segments
    }
}
