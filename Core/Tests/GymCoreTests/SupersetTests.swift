import Testing

@testable import GymCore

@Suite("Supersets")
struct SupersetTests {
    private struct Item: SupersetMember {
        let name: Character
        var supersetGroup: Int?
    }

    /// "a b1 c1" is a solo exercise followed by two exercises of group 1.
    private func items(_ text: String) -> [Item] {
        text.split(separator: " ").map {
            Item(name: $0.first ?? "?", supersetGroup: Int($0.dropFirst()))
        }
    }

    private func text(_ text: String, _ change: (inout [Item]) -> Void) -> String {
        var list = items(text)
        change(&list)
        return list.map { "\($0.name)\($0.supersetGroup.map(String.init) ?? "")" }.joined(
            separator: " "
        )
    }

    @Test(
        "a superset takes one number in the order of the day, whatever its stored group",
        arguments: [
            ("a b c1 d1 e", ["1", "2", "3A", "3B", "4"]),
            ("a7 b7 c d2 e2 f2", ["1A", "1B", "2", "3A", "3B", "3C"]),
            ("a5 b1 c d1", ["1", "2A", "3", "2B"]),
        ]
    )
    func labels(list: String, expected: [String]) {
        #expect(items(list).supersetLabels == expected)
    }

    @Test(
        "linking joins whole supersets and moves distant exercises next to each other",
        arguments: [
            ("a b c", 1, 2, "a b1 c1"),
            ("a b c", 2, 1, "a b1 c1"),
            ("a b c d", 0, 3, "a1 d1 b c"),
            ("a b c d", 3, 0, "b c d1 a1"),
            ("a1 b1 c2 d2", 1, 2, "a1 b1 c1 d1"),
            ("a b c3 d3", 0, 3, "a3 c3 d3 b"),
        ]
    )
    func linking(list: String, index: Int, other: Int, expected: String) {
        #expect(text(list) { $0.linkSuperset(index, with: other) } == expected)
    }

    @Test(
        "splitting separates exactly the two neighbors",
        arguments: [
            ("a1 b1", 0, "a b"),
            ("a1 b1 c1", 0, "a b2 c2"),
            ("a1 b1 c1 d1", 1, "a1 b1 c2 d2"),
            ("a1 b1 c", 1, "a1 b1 c"),
        ]
    )
    func splitting(list: String, index: Int, expected: String) {
        #expect(text(list) { $0.splitSuperset(after: index) } == expected)
    }

    @Test("removing one of a pair unlinks the other")
    func removing() {
        #expect(text("a1 b1 c") { $0.removeSupersetMember(at: 0) } == "b c")
        #expect(text("a1 b1 c1") { $0.removeSupersetMember(at: 1) } == "a1 c1")
    }

    @Test("gathering brings partners together at the first one")
    func gathering() {
        #expect(text("a1 b c1 d") { $0.gatherSupersets() } == "a1 c1 b d")
    }

    @Test(
        "moving takes only one exercise and dissolves links with something in between",
        arguments: [
            ("a1 b1 c", 0, 2, "b c a"),
            ("a1 b1 c", 2, 1, "a c b"),
            ("a1 b1 c", 0, 1, "b1 a1 c"),
            ("a1 b1 c", 2, 0, "c a1 b1"),
            ("a1 b1 c1 d", 3, 1, "a d b1 c1"),
            ("a1 b1 c1 d1 e", 4, 2, "a1 b1 e c2 d2"),
            ("a1 b1 c1 d", 0, 3, "b1 c1 d a"),
            ("a1 b1 c2 d2", 0, 2, "b c a d"),
            ("a b", 0, 5, "a b"),
        ]
    )
    func moving(list: String, source: Int, target: Int, expected: String) {
        #expect(text(list) { $0.moveExercise(from: source, to: target) } == expected)
    }

    @Test(
        "one step swaps linked exercises and passes a whole superset",
        arguments: [
            ("a b1 c1", 0, true, 2),
            ("a b1 c1", 1, false, 0),
            ("a b1 c1", 1, true, 2),
            ("a1 b1 c", 2, false, 0),
            ("a1 b1 c2 d2", 1, true, 3),
            ("a1 b1", 1, true, nil),
            ("a1 b1", 0, false, nil),
        ]
    )
    func stepping(list: String, index: Int, later: Bool, expected: Int?) {
        #expect(items(list).stepTarget(from: index, later: later) == expected)
    }
}
