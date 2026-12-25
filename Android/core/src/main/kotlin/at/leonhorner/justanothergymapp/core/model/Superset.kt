package at.leonhorner.justanothergymapp.core.model

/**
 * An exercise of a plan or workout that can share a [supersetGroup] with others of the same list.
 */
interface SupersetMember<T> {
    val supersetGroup: Int?

    fun withSupersetGroup(group: Int?): T
}

/**
 * Position labels such as "1", "2A", "2B", "3". A superset takes one number at the place of its
 * first exercise; the stored group number only identifies the superset and is never shown.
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

/**
 * Separates the exercise at [index] from the next one; two or more exercises on either side stay a
 * superset.
 */
fun <T : SupersetMember<T>> List<T>.splittingSupersetAfter(index: Int): List<T> {
    if (!isLinkedToNext(index)) return this
    val group = this[index].supersetGroup
    val newGroup = unusedSupersetGroup()
    return mapIndexed { i, item ->
            if (i > index && item.supersetGroup == group) item.withSupersetGroup(newGroup) else item
        }
        .clearingSingleSuperset(group)
        .clearingSingleSuperset(newGroup)
}

/** Removes the exercise at [index]; a partner that is left alone is no longer a superset. */
fun <T : SupersetMember<T>> List<T>.removingSupersetMember(index: Int): List<T> {
    val removed = getOrNull(index) ?: return this
    return filterIndexed { i, _ -> i != index }.clearingSingleSuperset(removed.supersetGroup)
}

/**
 * Places the exercises of each superset next to each other, at the position of its first exercise.
 */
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
 * Moves one exercise to [target]; nothing else moves with it. Linked exercises stay linked only
 * while they are next to each other, so an exercise between them dissolves their link and never
 * joins them.
 */
fun <T : SupersetMember<T>> List<T>.movingExercise(source: Int, target: Int): List<T> {
    if (source !in indices || target !in indices || source == target) return this
    return toMutableList().apply { add(target, removeAt(source)) }.unlinkingSeparatedExercises()
}

/**
 * Where the exercise at [index] goes when it moves one step: it swaps with a linked neighbor and
 * passes another exercise or a complete superset. Null at the edge of the list.
 */
fun List<SupersetMember<*>>.stepTarget(index: Int, later: Boolean): Int? {
    val neighbor = if (later) index + 1 else index - 1
    if (index !in indices || neighbor !in indices) return null
    if (isLinkedToNext(minOf(index, neighbor))) return neighbor
    var target = neighbor
    while (isLinkedToNext(if (later) target else target - 1)) target += if (later) 1 else -1
    return target
}

/**
 * Dissolves supersets where other exercises are in between. Two or more neighbors stay a superset.
 */
fun <T : SupersetMember<T>> List<T>.unlinkingSeparatedExercises(): List<T> {
    val result = toMutableList()
    val seen = mutableSetOf<Int>()
    var start = 0
    while (start < size) {
        var end = start
        while (result.isLinkedToNext(end)) end++
        val group = result[start].supersetGroup
        if (group != null) {
            val kept =
                when {
                    start == end -> null
                    seen.add(group) -> group
                    else -> result.unusedSupersetGroup().also { seen.add(it) }
                }
            for (i in start..end) result[i] = result[i].withSupersetGroup(kept)
        }
        start = end + 1
    }
    return result
}

private fun List<SupersetMember<*>>.supersetIndices(index: Int): List<Int> {
    val group = this[index].supersetGroup ?: return listOf(index)
    return indices.filter { this[it].supersetGroup == group }
}

private fun List<SupersetMember<*>>.unusedSupersetGroup(): Int =
    (mapNotNull { it.supersetGroup }.maxOrNull() ?: 0) + 1

private fun <T : SupersetMember<T>> List<T>.clearingSingleSuperset(group: Int?): List<T> {
    if (group == null || count { it.supersetGroup == group } != 1) return this
    return map { if (it.supersetGroup == group) it.withSupersetGroup(null) else it }
}
