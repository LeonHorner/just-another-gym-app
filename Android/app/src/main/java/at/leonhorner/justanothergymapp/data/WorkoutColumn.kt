package at.leonhorner.justanothergymapp.data

/** Optional column next to weight and repetitions in a running workout. */
enum class WorkoutColumn(val rawValue: String) {
    None("none"),
    Rir("rir"),

    /** Estimated 10RM of each set with the comparison to the previous session. */
    TenRM("tenRM");

    companion object {
        /** [showedRIRColumn] is the switch that older versions stored instead of a choice. */
        fun fromStored(raw: String?, showedRIRColumn: Boolean): WorkoutColumn =
            entries.firstOrNull { it.rawValue == raw } ?: if (showedRIRColumn) Rir else None
    }
}
