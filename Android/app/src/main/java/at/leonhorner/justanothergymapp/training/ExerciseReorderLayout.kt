package at.leonhorner.justanothergymapp.training

/** Horizontal extent of an exercise pill inside the strip, in pixels. */
data class PillBounds(val left: Float, val right: Float) {
    val width: Float get() = right - left
    val center: Float get() = (left + right) / 2f
}

/** Geometry of the live reorder preview: which slot the dragged exercise or superset takes and how far the others move aside. */
object ExerciseReorderLayout {
    /** Extent of all pills of [block] together. */
    fun boundsOf(block: IntRange, pills: List<PillBounds>): PillBounds? {
        val first = pills.getOrNull(block.first) ?: return null
        val last = pills.getOrNull(block.last) ?: return null
        return PillBounds(first.left, last.right)
    }

    /**
     * Index at the far end of the farthest block whose center the leading edge of the dragged block has passed,
     * or the start of [source] while none is passed. [blocks] are the single exercises and supersets of the strip.
     */
    fun targetIndex(source: IntRange, translation: Float, pills: List<PillBounds>, blocks: List<IntRange>): Int {
        val dragged = boundsOf(source, pills) ?: return source.first
        fun center(block: IntRange) = boundsOf(block, pills)?.center ?: 0f
        val passed = if (translation > 0f) {
            blocks.lastOrNull { it.first > source.last && dragged.right + translation > center(it) }?.last
        } else {
            blocks.firstOrNull { it.last < source.first && dragged.left + translation < center(it) }?.first
        }
        return passed ?: source.first
    }

    /** Offset of the pill at [index] while the block [source] hovers over the slot [target]. */
    fun displacement(index: Int, source: IntRange, target: Int, draggedWidth: Float, spacing: Float): Float = when (index) {
        in (source.last + 1)..target -> -(draggedWidth + spacing)
        in target until source.first -> draggedWidth + spacing
        else -> 0f
    }
}
