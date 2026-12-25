/// An exercise of a plan or workout that can share a `supersetGroup` with others of the same list.
public protocol SupersetMember {
    var supersetGroup: Int? { get set }
}

extension PlanExercise: SupersetMember {}

extension Array where Element: SupersetMember {
    /// Position labels such as "1", "2A", "2B", "3". A superset takes one number at the place of its first
    /// exercise; the stored group number only identifies the superset and is never shown.
    public var supersetLabels: [String] {
        let sizes = Dictionary(grouping: compactMap(\.supersetGroup), by: { $0 }).mapValues(\.count)
        var numbers: [Int: Int] = [:]
        var used: [Int: Int] = [:]
        var last = 0
        return map { item in
            guard let group = item.supersetGroup, sizes[group, default: 0] >= 2 else {
                last += 1
                return "\(last)"
            }
            if numbers[group] == nil {
                last += 1
                numbers[group] = last
            }
            let position = used[group, default: 0]
            used[group] = position + 1
            let letter = Character(UnicodeScalar(UInt8(65 + position % 26)))
            return "\(numbers[group] ?? last)\(letter)"
        }
    }

    public func isLinkedToNext(_ index: Int) -> Bool {
        guard indices.contains(index), indices.contains(index + 1),
            let group = self[index].supersetGroup
        else {
            return false
        }
        return self[index + 1].supersetGroup == group
    }

    /// Joins the exercises at `index` and `other`, including the supersets they already belong to.
    /// Exercises that are not next to each other yet move directly behind the superset of `index`.
    public mutating func linkSuperset(_ index: Int, with other: Int) {
        guard indices.contains(index), indices.contains(other) else { return }
        let base = supersetIndices(of: index)
        guard !base.contains(other), let end = base.last else { return }
        let joining = supersetIndices(of: other)
        let group = self[index].supersetGroup ?? self[other].supersetGroup ?? unusedSupersetGroup

        let members = (base + joining).sorted()
        for member in members {
            self[member].supersetGroup = group
        }
        guard members[members.count - 1] - members[0] != members.count - 1 else { return }
        let front = indices.filter { $0 <= end && !joining.contains($0) }
        let back = indices.filter { $0 > end && !joining.contains($0) }
        self = (front + joining + back).map { self[$0] }
    }

    /// Separates the exercise at `index` from the next one; two or more exercises on either side stay a superset.
    public mutating func splitSuperset(after index: Int) {
        guard isLinkedToNext(index), let group = self[index].supersetGroup else { return }
        let newGroup = unusedSupersetGroup
        for i in indices where i > index && self[i].supersetGroup == group {
            self[i].supersetGroup = newGroup
        }
        clearSingleSuperset(group)
        clearSingleSuperset(newGroup)
    }

    /// Removes the exercise at `index`; a partner that is left alone is no longer a superset.
    public mutating func removeSupersetMember(at index: Int) {
        guard indices.contains(index) else { return }
        let removed = remove(at: index)
        clearSingleSuperset(removed.supersetGroup)
    }

    /// Places the exercises of each superset next to each other, at the position of its first exercise.
    public mutating func gatherSupersets() {
        var seen: Set<Int> = []
        self = flatMap { item -> [Element] in
            guard let group = item.supersetGroup else { return [item] }
            return seen.insert(group).inserted ? filter { $0.supersetGroup == group } : []
        }
    }

    /// Moves one exercise to `target`; nothing else moves with it. Linked exercises stay linked only while they are
    /// next to each other, so an exercise between them dissolves their link and never joins them.
    public mutating func moveExercise(from source: Int, to target: Int) {
        guard indices.contains(source), indices.contains(target), source != target else { return }
        insert(remove(at: source), at: target)
        unlinkSeparatedExercises()
    }

    /// Where the exercise at `index` goes when it moves one step: it swaps with a linked neighbor and passes
    /// another exercise or a complete superset. Nil at the edge of the list.
    public func stepTarget(from index: Int, later: Bool) -> Int? {
        let neighbor = later ? index + 1 : index - 1
        guard indices.contains(index), indices.contains(neighbor) else { return nil }
        guard !isLinkedToNext(Swift.min(index, neighbor)) else { return neighbor }
        var target = neighbor
        while isLinkedToNext(later ? target : target - 1) { target += later ? 1 : -1 }
        return target
    }

    /// Dissolves supersets where other exercises are in between. Two or more neighbors stay a superset.
    public mutating func unlinkSeparatedExercises() {
        var seen: Set<Int> = []
        var start = 0
        while start < count {
            var end = start
            while isLinkedToNext(end) { end += 1 }
            if let group = self[start].supersetGroup {
                if start == end {
                    self[start].supersetGroup = nil
                } else if !seen.insert(group).inserted {
                    let newGroup = unusedSupersetGroup
                    seen.insert(newGroup)
                    for index in start...end {
                        self[index].supersetGroup = newGroup
                    }
                }
            }
            start = end + 1
        }
    }

    private func supersetIndices(of index: Int) -> [Int] {
        guard let group = self[index].supersetGroup else { return [index] }
        return indices.filter { self[$0].supersetGroup == group }
    }

    private var unusedSupersetGroup: Int {
        (compactMap(\.supersetGroup).max() ?? 0) + 1
    }

    private mutating func clearSingleSuperset(_ group: Int?) {
        guard let group else { return }
        let members = indices.filter { self[$0].supersetGroup == group }
        if members.count == 1 {
            self[members[0]].supersetGroup = nil
        }
    }
}
