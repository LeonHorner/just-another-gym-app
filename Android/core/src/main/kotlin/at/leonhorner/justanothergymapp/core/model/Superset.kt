package at.leonhorner.justanothergymapp.core.model

/** An exercise of a plan or workout that can share a [supersetGroup] with others of the same list. */
interface SupersetMember<T> {
    val supersetGroup: Int?

    fun withSupersetGroup(group: Int?): T
}

/**
 * Position labels such as "1", "2A", "2B", "3". A superset takes one number at the place of its first exercise;
 * the stored group number only identifies the superset and is never shown.
 */
fun List<SupersetMember<*>>.supersetLabels(): List<String> {
    val sizes = mapNotNull { it.supersetGroup }.groupingBy { it }.eachCount()
    val numbers = mutableMapOf<Int, Int>()
    val used = mutableMapOf<Int, Int>()
    var next = 1
    return map { item ->
        val group = item.supersetGroup
        if (group == null || sizes.getValue(group) < 2) return@map "${next++}"
        val number = numbers.getOrPut(group) { next++ }
        val position = used.getOrDefault(group, 0)
        used[group] = position + 1
        "$number${'A' + position % 26}"
    }
}

fun List<SupersetMember<*>>.isLinkedToNext(index: Int): Boolean {
    val group = getOrNull(index)?.supersetGroup ?: return false
    return getOrNull(index + 1)?.supersetGroup == group
}

/**
 * Joins the exercises at [index] and [other], including the supersets they already belong to.
 * Exercises that are not next to each other yet move directly behind the superset of [index].
 */
fun <T : SupersetMember<T>> List<T>.linkingSuperset(index: Int, other: Int): List<T> {
    if (index !in indices || other !in indices) return this
    val base = supersetIndices(index)
    if (other in base) return this
    val joining = supersetIndices(other)
    val group = this[index].supersetGroup ?: this[other].supersetGroup ?: unusedSupersetGroup()

    val members = (base + joining).sorted()
    val linked = mapIndexed { i, item -> if (i in members) item.withSupersetGroup(group) else item }
    if (members.last() - members.first() == members.lastIndex) return linked
    val end = base.last()
    return linked.filterIndexed { i, _ -> i <= end && i !in joining } +
        joining.map { linked[it] } +
        linked.filterIndexed { i, _ -> i > end && i !in joining }
}

/** Separates the exercise at [index] from the next one; two or more exercises on either side stay a superset. */
fun <T : SupersetMember<T>> List<T>.splittingSupersetAfter(index: Int): List<T> {
    if (!isLinkedToNext(index)) return this
    val group = this[index].supersetGroup
    val newGroup = unusedSupersetGroup()
    return mapIndexed { i, item -> if (i > index && item.supersetGroup == group) item.withSupersetGroup(newGroup) else item }
        .clearingSingleSuperset(group)
        .clearingSingleSuperset(newGroup)
}

/** Removes the exercise at [index]; a partner that is left alone is no longer a superset. */
fun <T : SupersetMember<T>> List<T>.removingSupersetMember(index: Int): List<T> {
    val removed = getOrNull(index) ?: return this
    return filterIndexed { i, _ -> i != index }.clearingSingleSuperset(removed.supersetGroup)
}

/** Places the exercises of each superset next to each other, at the position of its first exercise. */
fun <T : SupersetMember<T>> List<T>.gatheringSupersets(): List<T> {
    val seen = mutableSetOf<Int>()
    return flatMap { item ->
        val group = item.supersetGroup
        when {
            group == null -> listOf(item)
            seen.add(group) -> filter { it.supersetGroup == group }
            else -> emptyList()
        }
    }
}

/**
 * Moves the exercise at [index] one place earlier or later. Inside a superset the exercises swap;
 * across its edge the whole superset moves, so that supersets never get torn apart.
 */
fun <T : SupersetMember<T>> List<T>.movingSupersetMember(index: Int, later: Boolean): List<T> {
    val neighbor = if (later) index + 1 else index - 1
    if (index !in indices || neighbor !in indices) return this
    val first = minOf(index, neighbor)
    val (front, back) = if (isLinkedToNext(first)) {
        first..first to first + 1..first + 1
    } else {
        var start = first
        while (start > 0 && isLinkedToNext(start - 1)) start--
        var end = first + 1
        while (isLinkedToNext(end)) end++
        start..first to first + 1..end
    }
    return take(front.first) + slice(back) + slice(front) + drop(back.last + 1)
}

/** Positions of the exercise at [index] and the linked exercises next to it. */
fun List<SupersetMember<*>>.supersetBlock(index: Int): IntRange {
    var start = index
    var end = index
    while (isLinkedToNext(start - 1)) start--
    while (isLinkedToNext(end)) end++
    return start..end
}

/** The list as single exercises and complete supersets, in order. */
fun List<SupersetMember<*>>.supersetBlocks(): List<IntRange> = buildList {
    while ((lastOrNull()?.last ?: -1) < this@supersetBlocks.lastIndex) {
        add(this@supersetBlocks.supersetBlock((lastOrNull()?.last ?: -1) + 1))
    }
}

/**
 * Moves the exercise at [source] and its whole superset to the place of the exercise at [target].
 * A superset at the target is passed completely, so that no superset is ever torn apart.
 */
fun <T : SupersetMember<T>> List<T>.movingSuperset(source: Int, target: Int): List<T> {
    if (source !in indices || target !in indices) return this
    val block = supersetBlock(source)
    if (target in block) return this
    val passed = supersetBlock(target)
    val rest = filterIndexed { i, _ -> i !in block }
    val insertion = if (target > source) passed.last + 1 - block.count() else passed.first
    return rest.take(insertion) + slice(block) + rest.drop(insertion)
}

private fun List<SupersetMember<*>>.supersetIndices(index: Int): List<Int> {
    val group = this[index].supersetGroup ?: return listOf(index)
    return indices.filter { this[it].supersetGroup == group }
}

private fun List<SupersetMember<*>>.unusedSupersetGroup(): Int = (mapNotNull { it.supersetGroup }.maxOrNull() ?: 0) + 1

private fun <T : SupersetMember<T>> List<T>.clearingSingleSuperset(group: Int?): List<T> {
    if (group == null || count { it.supersetGroup == group } != 1) return this
    return map { if (it.supersetGroup == group) it.withSupersetGroup(null) else it }
}
