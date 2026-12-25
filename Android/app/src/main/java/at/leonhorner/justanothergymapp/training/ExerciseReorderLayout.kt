package at.leonhorner.justanothergymapp.training

/** Horizontal extent of an exercise pill inside the strip, in pixels. */
data class PillBounds(val left: Float, val right: Float) {
    val width: Float
        get() = right - left

    val center: Float
        get() = (left + right) / 2f
}

/**
 * Geometry of the live reorder preview: which slot the dragged pill takes and how far the others
 * move aside.
 */
object ExerciseReorderLayout {
    /**
     * The dragged pill takes the slot of the farthest pill whose center its leading edge has
     * passed.
     */
    fun targetIndex(source: Int, translation: Float, pills: List<PillBounds>): Int {
        val dragged = pills.getOrNull(source) ?: return source
        val passed =
            if (translation > 0f) {
                pills.indices.lastOrNull {
                    it > source && dragged.right + translation > pills[it].center
                }
            } else {
                pills.indices.firstOrNull {
                    it < source && dragged.left + translation < pills[it].center
                }
            }
        return passed ?: source
    }

    /** Offset of the pill at [index] while the pill at [source] hovers over the slot [target]. */
    fun displacement(
        index: Int,
        source: Int,
        target: Int,
        draggedWidth: Float,
        spacing: Float,
    ): Float =
        when (index) {
            in (source + 1)..target -> -(draggedWidth + spacing)
            in target until source -> draggedWidth + spacing
            else -> 0f
        }
}
