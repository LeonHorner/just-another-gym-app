package at.leonhorner.justanothergymapp.core.statistics

/** A working set compared with the same set of the previous session. */
data class SetComparison(
    val result: Result,
    /** Change of the estimated 10RM in kilograms, or `null` if the exercise has none. */
    val tenRMDifference: Double?,
    val repsDifference: Int,
) {
    enum class Result {
        Better,
        /** As many repetitions as match the previous set, to the nearest whole number. */
        Equal,
        Lower,
    }
}
