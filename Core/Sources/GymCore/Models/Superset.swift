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
        guard indices.contains(index), indices.contains(index + 1), let group = self[index].supersetGroup else {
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

    /// Moves the exercise at `index` one place earlier or later. Inside a superset the exercises swap;
    /// across its edge the whole superset moves, so that supersets never get torn apart.
    public mutating func moveSupersetMember(at index: Int, later: Bool) {
        let first = later ? index : index - 1
        guard indices.contains(first), indices.contains(first + 1) else { return }
        var start = first
        var end = first + 1
        if !isLinkedToNext(first) {
            while isLinkedToNext(start - 1) { start -= 1 }
            while isLinkedToNext(end) { end += 1 }
        }
        let swapped = Array(self[(first + 1)...end]) + Array(self[start...first])
        replaceSubrange(start...end, with: swapped)
    }

    /// Moves one exercise freely, for example by drag and drop. Dropped between two linked exercises it joins
    /// their superset; dropped away from its own superset it leaves it.
    public mutating func moveSupersetMember(from source: Int, to target: Int) {
        guard indices.contains(source), indices.contains(target), source != target else { return }
        let item = remove(at: source)
        insert(item, at: target)
        let previous = target > 0 ? self[target - 1].supersetGroup : nil
        let next = target + 1 < count ? self[target + 1].supersetGroup : nil
        let own = item.supersetGroup
        if let previous, previous == next {
            self[target].supersetGroup = previous
        } else if own != previous && own != next {
            self[target].supersetGroup = nil
        }
        clearSingleSuperset(own)
    }

    /// Positions of the exercise at `index` and the linked exercises next to it.
    public func supersetBlock(at index: Int) -> ClosedRange<Int> {
        var start = index
        var end = index
        while isLinkedToNext(start - 1) { start -= 1 }
        while isLinkedToNext(end) { end += 1 }
        return start...end
    }

    /// The list as single exercises and complete supersets, in order.
    public var supersetBlocks: [ClosedRange<Int>] {
        var blocks: [ClosedRange<Int>] = []
        while (blocks.last?.upperBound ?? -1) < count - 1 {
            blocks.append(supersetBlock(at: (blocks.last?.upperBound ?? -1) + 1))
        }
        return blocks
    }

    /// Moves the exercise at `source` and its whole superset to the place of the exercise at `target`.
    /// A superset at the target is passed completely, so that no superset is ever torn apart.
    public mutating func moveSuperset(from source: Int, to target: Int) {
        guard indices.contains(source), indices.contains(target) else { return }
        let block = supersetBlock(at: source)
        guard !block.contains(target) else { return }
        let passed = supersetBlock(at: target)
        let moved = Array(self[block])
        let insertion = target > source ? passed.upperBound + 1 - block.count : passed.lowerBound
        removeSubrange(block)
        insert(contentsOf: moved, at: insertion)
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
