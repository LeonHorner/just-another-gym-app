package at.leonhorner.justanothergymapp.ui.training

/** Where a set row shows the previous performance. Chosen once for the whole table. */
enum class SetTableLayout {
    /** All values in one line, with the previous performance as a column. */
    PreviousInColumn,

    /** Values in one line, with the previous performance below them. */
    PreviousBelow,

    /** One value per line, for large font sizes. */
    Stacked;

    companion object {
        /** First layout that shows every value in full. All widths use the same unit. */
        fun choose(availableWidth: Float, cellsWidth: Float, previousWidth: Float): SetTableLayout =
            when {
                cellsWidth + previousWidth <= availableWidth -> PreviousInColumn
                cellsWidth <= availableWidth -> PreviousBelow
                else -> Stacked
            }
    }
}
