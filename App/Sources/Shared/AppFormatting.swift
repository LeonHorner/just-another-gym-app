import Foundation
import GymCore
import SwiftUI

/// Locale-aware formatting helpers for weights, sets, durations, and progression copy.
enum AppFormatting {
    /// Number to show in `unit` for a weight stored in kilograms.
    static func formatWeightNumber(_ kilograms: Double, unit: WeightUnit) -> String {
        formatNumber(unit.value(fromKilograms: kilograms))
    }

    /// Training volume as a whole number, because decimals say nothing in sums of thousands.
    static func formatVolume(_ kilograms: Double, unit: WeightUnit) -> String {
        "\(formatNumber(unit.value(fromKilograms: kilograms).rounded())) \(unit.rawValue)"
    }

    /// `value` is in kilograms, like every weight passed to these helpers, and shown in `unit`.
    static func formatWeight(_ value: Double?, kind: WeightKind = .absolute, unit: WeightUnit)
        -> String
    {
        if kind == .bodyweight {
            return String(appLocalized: "BW")
        }
        guard let value else {
            return "—"
        }
        let formatted = formatWeightNumber(value, unit: unit)
        switch kind {
        case .absolute:
            return "\(formatted) \(unit.rawValue)"
        case .added:
            return "+\(formatted) \(unit.rawValue)"
        case .assisted:
            return "−\(formatted) \(unit.rawValue)"
        case .bodyweight:
            return String(appLocalized: "BW")
        }
    }

    /// A sum with the body weight, rounded to the decimal that a scale shows.
    static func formatTotalLoad(_ kilograms: Double, unit: WeightUnit) -> String {
        "\(formatNumber(roundedToTenth(kilograms, unit: unit))) \(unit.rawValue)"
    }

    private static func formatSigned(_ value: Double) -> String {
        let sign = value > 0 ? "+" : value < 0 ? "−" : "±"
        return "\(sign)\(formatNumber(abs(value)))"
    }

    /// Development of a variant, for example "+2.5 kg" or "+2 reps". Nil without two sessions to compare.
    static func formatTrendChange(_ trend: VariantTrend, unit: WeightUnit) -> String? {
        trend.change.map { change in
            trend.metric == .reps
                ? String(appLocalized: "\(formatSigned(change)) reps")
                : "\(formatSigned(roundedToTenth(change, unit: unit))) \(unit.rawValue)"
        }
    }

    /// Weight and repetitions of the last top set, for example "80 kg × 8".
    static func formatTopSet(_ trend: VariantTrend, variant: Variant?, unit: WeightUnit) -> String {
        let weight = formatWeight(
            trend.topSetWeight,
            kind: variant?.weightKind ?? .absolute,
            unit: unit
        )
        return "\(weight) × \(trend.topSetReps)"
    }

    /// Explains the line and the change next to an exercise in the statistics.
    static var trendNote: String {
        String(appLocalized: "Est. 1RM, last 12 weeks")
    }

    /// Development of the body weight in the period, for example "−1.4 kg in 12 weeks".
    static func formatWeightChange(
        _ kilograms: Double,
        in period: BodyWeightPeriod,
        unit: WeightUnit
    ) -> String {
        let change = "\(formatSigned(roundedToTenth(kilograms, unit: unit))) \(unit.rawValue)"
        switch period {
        case .fourWeeks: return String(appLocalized: "\(change) in 4 weeks")
        case .twelveWeeks: return String(appLocalized: "\(change) in 12 weeks")
        case .all: return String(appLocalized: "\(change) in total")
        }
    }

    /// Estimated 10RM in `unit`, rounded to one decimal, because it is no weight that can be loaded.
    static func formatTenRM(_ kilograms: Double, unit: WeightUnit) -> String {
        formatNumber(roundedToTenth(kilograms, unit: unit))
    }

    /// Short text below the 10RM of a set, for example "▲ +1.1" or "≈ equal". Shows repetitions without a 10RM.
    static func formatComparison(_ comparison: SetComparison, unit: WeightUnit) -> String {
        switch comparison.result {
        case .better: return "▲ \(formatDifference(comparison, unit: unit))"
        case .equal: return "≈ \(String(appLocalized: "equal"))"
        case .lower: return "▼ \(formatDifference(comparison, unit: unit))"
        }
    }

    /// The comparison in words, for VoiceOver.
    static func spokenComparison(_ comparison: SetComparison, unit: WeightUnit) -> String {
        let difference = formatDifference(comparison, unit: unit)
        switch comparison.result {
        case .better:
            return "\(String(appLocalized: "better than last time")), \(difference)"
        case .equal:
            return String(appLocalized: "about the same as last time")
        case .lower:
            return "\(String(appLocalized: "less than last time")), \(difference)"
        }
    }

    private static func formatDifference(_ comparison: SetComparison, unit: WeightUnit) -> String {
        guard let kilograms = comparison.tenRMDifference else {
            let reps = comparison.repsDifference
            return "\(reps < 0 ? "−" : "+")\(abs(reps))"
        }
        let rounded = roundedToTenth(kilograms, unit: unit)
        // With very light weights a repetition is less than a tenth, which must not read as no difference.
        let value = rounded == 0 ? unit.value(fromKilograms: kilograms) : rounded
        return "\(kilograms < 0 ? "−" : "+")\(formatNumber(abs(value)))"
    }

    private static func roundedToTenth(_ kilograms: Double, unit: WeightUnit) -> Double {
        let value = unit == .kg ? kilograms : kilograms / WeightUnit.kilogramsPerPound
        return (value * 10).rounded() / 10
    }

    static func formatSignedWeightCell(_ value: Double?, kind: WeightKind, unit: WeightUnit)
        -> String
    {
        if kind == .bodyweight {
            return String(appLocalized: "BW")
        }
        guard let value else { return "—" }
        let formatted = formatWeightNumber(value, unit: unit)
        switch kind {
        case .assisted: return "−\(formatted)"
        case .added: return "+\(formatted)"
        case .absolute: return formatted
        case .bodyweight: return String(appLocalized: "BW")
        }
    }

    static func formatMachineLoadCue(_ breakdown: Variant.MachineLoadBreakdown, unit: WeightUnit)
        -> String
    {
        let val = formatWeightNumber(breakdown.value, unit: unit)
        switch breakdown.kind {
        case .assistedMachineSetting:
            return String(appLocalized: "On machine: −\(val) \(unit.rawValue)")
        case .additionalPlates:
            return String(appLocalized: "Load plates: \(val) \(unit.rawValue)")
        case .totalAddedWithBase:
            return String(appLocalized: "With base: +\(val) \(unit.rawValue)")
        }
    }

    /// The plates to load, for example "20 + 2 × 2.5 kg per side".
    static func formatPlates(_ breakdown: PlateBreakdown, unit: WeightUnit) -> String {
        guard !breakdown.plates.isEmpty else { return String(appLocalized: "No plates") }
        let plates = breakdown.plates
            .map { stack in
                let weight = formatWeightNumber(stack.weight, unit: unit)
                return stack.count > 1 ? "\(stack.count) × \(weight)" : weight
            }
            .joined(separator: " + ")
        switch breakdown.loading {
        case .perSide: return String(appLocalized: "\(plates) \(unit.rawValue) per side")
        case .total: return "\(plates) \(unit.rawValue)"
        }
    }

    /// Names the weight the plates can reach and how far it is from the target.
    static func formatNearestWeight(_ breakdown: PlateBreakdown, kind: WeightKind, unit: WeightUnit)
        -> String
    {
        let nearest = formatWeight(breakdown.achievableWeight, kind: kind, unit: unit)
        let difference =
            "\(breakdown.difference < 0 ? "−" : "+")\(formatWeight(abs(breakdown.difference), unit: unit))"
        return String(appLocalized: "Nearest possible: \(nearest) (\(difference))")
    }

    static func formatPlateSummary(_ plateSet: PlateSet, unit: WeightUnit) -> String {
        "\(plateSet.plates.map { formatWeightNumber($0.weight, unit: unit) }.joined(separator: " · ")) \(unit.rawValue)"
    }

    static func plateLoadingLabel(_ loading: PlateLoading) -> String {
        switch loading {
        case .perSide: return String(appLocalized: "Per side")
        case .total: return String(appLocalized: "In total")
        }
    }

    static func effectiveLocale() -> Locale {
        AppLocalization.shared.current.locale
    }

    static var dateLocale: Locale {
        AppLocalization.shared.current.dateLocale
    }

    /// Use this instead of `Date.formatted`, which keeps the language of the app launch.
    static func formatDate(
        _ value: Date,
        date: Date.FormatStyle.DateStyle,
        time: Date.FormatStyle.TimeStyle
    ) -> String {
        value.formatted(Date.FormatStyle(date: date, time: time, locale: dateLocale))
    }

    /// "Today", "Yesterday" or the number of calendar days since `value`.
    static func formatAge(of value: Date, now: Date, calendar: Calendar = .current) -> String {
        let days =
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: value),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
        if days <= 0 { return String(appLocalized: "Today") }
        return days == 1
            ? String(appLocalized: "Yesterday")
            : String(appLocalized: "\(days) days ago")
    }

    static func formatNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = effectiveLocale()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%g", value)
    }

    /// Weekly sets with one decimal, because secondary muscles count half. The singular follows the shown number.
    static func formatSetCount(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == 1
            ? String(appLocalized: "1 set")
            : String(appLocalized: "\(formatNumber(rounded)) sets")
    }

    static func formatDuration(seconds: Int?) -> String {
        guard let seconds, seconds > 0 else { return "—" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(max(1, minutes)) min"
    }

    static func formatCountdown(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }

    static func formatSetCompact(_ set: WorkoutSet, unit: WeightUnit, kind: WeightKind = .absolute)
        -> String
    {
        let repsPart = set.reps.map { "\($0)" } ?? "—"
        if kind == .bodyweight {
            return "\(String(appLocalized: "BW")) × \(repsPart)"
        }
        guard let weight = set.weight else {
            return "— × \(repsPart)"
        }
        let w = formatWeightNumber(weight, unit: unit)
        switch kind {
        case .added: return "+\(w) × \(repsPart)"
        case .assisted: return "−\(w) × \(repsPart)"
        default: return "\(w) × \(repsPart)"
        }
    }

    /// All sets of an exercise in short form: the weight is only repeated when it changes, for example
    /// "60 kg × 10 · 9, 55 kg × 12".
    static func formatSets(_ sets: [WorkoutSet], kind: WeightKind, unit: WeightUnit) -> String {
        /// Repetitions of further sets with the same weight are added while `isOpen`.
        var groups: [(isOpen: Bool, weight: Double?, text: String)] = []
        for set in sets {
            let isOpen =
                set.reps != nil && set.distanceMeters == nil && set.durationSeconds == nil
            let weight = kind == .bodyweight ? nil : set.weight
            if isOpen, let last = groups.last, last.isOpen, last.weight == weight {
                groups[groups.count - 1].text += " · \(set.reps ?? 0)"
            } else {
                groups.append((isOpen, weight, formatLoggedSet(set, kind: kind, unit: unit)))
            }
        }
        return groups.map(\.text).joined(separator: ", ")
    }

    /// Full description of a logged set, including cardio-style sets without weight and repetitions.
    static func formatLoggedSet(_ set: WorkoutSet, kind: WeightKind, unit: WeightUnit) -> String {
        var parts: [String] = []
        if let distance = set.distanceMeters {
            parts.append("\(formatNumber(distance)) m")
        }
        if let duration = set.durationSeconds {
            parts.append(formatCountdown(seconds: duration))
        }
        if parts.isEmpty || set.weight != nil || set.reps != nil {
            let reps = set.reps.map { "\($0)" } ?? "—"
            parts.insert("\(formatWeight(set.weight, kind: kind, unit: unit)) × \(reps)", at: 0)
        }
        return parts.joined(separator: " · ")
    }

    static func improvementText(
        _ improvement: WorkoutImprovement,
        kind: WeightKind,
        unit: WeightUnit
    ) -> String {
        switch improvement {
        case .moreWeight(let from, let to):
            let difference = formatWeight(abs(to - from), unit: unit)
            return kind == .assisted
                ? String(appLocalized: "\(difference) less assistance than last time")
                : String(appLocalized: "\(difference) more than last time")
        case .moreReps(let count):
            return count == 1
                ? String(appLocalized: "1 more rep than last time")
                : String(appLocalized: "\(count) more reps than last time")
        case .recordWeight(let weight):
            return String(
                appLocalized: "New best weight: \(formatWeight(weight, kind: kind, unit: unit))"
            )
        case .recordReps(let reps):
            return String(appLocalized: "New best reps: \(reps)")
        case .recordEstimated1RM(let weight):
            return String(
                appLocalized: "New best estimated 1RM: \(formatWeight(weight, unit: unit))"
            )
        }
    }

    static func formatImprovedExerciseCount(_ count: Int) -> String {
        count == 1
            ? String(appLocalized: "Improved in 1 exercise")
            : String(appLocalized: "Improved in \(count) exercises")
    }

    static func formatRepRange(_ range: RepRange) -> String {
        if range.min == range.max {
            return "\(range.min)"
        }
        return "\(range.min)–\(range.max)"
    }

    static func weightKindLabel(_ kind: WeightKind) -> String {
        switch kind {
        case .absolute: return String(appLocalized: "Total weight")
        case .added: return String(appLocalized: "Added weight")
        case .assisted: return String(appLocalized: "Assisted weight")
        case .bodyweight: return String(appLocalized: "Bodyweight")
        }
    }

    static func rationaleText(_ rationale: ProgressionRationale) -> String {
        switch rationale {
        case .noHistory:
            return String(appLocalized: "No previous session yet — log your starting weight.")
        case .allWorkingSetsReachedMax:
            return String(appLocalized: "All working sets hit the top of the range — move up now.")
        case .laterSetWasBetter:
            return String(
                appLocalized:
                    "A heavier set beat your first one last time — start with that weight."
            )
        case .holdAndAddRep:
            return String(appLocalized: "Hold weight and aim for +1 rep per set.")
        case .firstSetBelowMin:
            return String(
                appLocalized: "First working set was below target — step down one increment."
            )
        case .stagnationDetected(let count):
            return String(appLocalized: "No progress for \(count) sessions.")
        case .afterBreak(let weeks):
            return String(
                appLocalized:
                    "Last done \(weeks) weeks ago: same reps as last time, no increase yet."
            )
        case .inSessionReduction(let repMin):
            return String(
                appLocalized: "Below \(repMin) reps — lighter weight suggested for remaining sets."
            )
        }
    }

    static func parseDecimalInput(_ raw: String) -> Double? {
        let normalized =
            raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    static func formatExerciseCount(_ count: Int) -> String {
        count == 1
            ? String(appLocalized: "1 exercise")
            : String(appLocalized: "\(count) exercises")
    }

    static func formatAvailableVariantCount(_ count: Int) -> String {
        count == 1
            ? String(appLocalized: "1 available variant")
            : String(appLocalized: "\(count) available variants")
    }

    static func formatSessionCount(_ count: Int) -> String {
        count == 1
            ? String(appLocalized: "1 workout")
            : String(appLocalized: "\(count) workouts")
    }

    /// Planned duration of a plan; nil for a plan without an end.
    static func formatPlanDuration(_ cycles: Int?) -> String {
        guard let cycles else { return String(appLocalized: "Unlimited") }
        return cycles == 1
            ? String(appLocalized: "1 cycle")
            : String(appLocalized: "\(cycles) cycles")
    }

    /// Cycle number with the progress in days, for example "Cycle 3 of 8 · 1 of 4 days done".
    static func formatCycle(_ status: PlanCycleStatus) -> String {
        let number =
            if let duration = status.durationCycles, !status.isDurationCompleted {
                String(appLocalized: "Cycle \(status.number) of \(duration)")
            } else {
                String(appLocalized: "Cycle \(status.number)")
            }
        let progress = String(
            appLocalized: "\(status.finishedDayCount) of \(status.totalDayCount) days done"
        )
        return "\(number) · \(progress)"
    }

    static func restartTitle(_ restart: PlanDayRestart, dayName: String) -> String {
        switch restart {
        case .alreadyTrained: String(appLocalized: "Train \(dayName) again?")
        case .makesUpSkip: String(appLocalized: "Make up \(dayName)?")
        }
    }

    /// Says what training a finished day again means for the cycle.
    static func restartMessage(_ restart: PlanDayRestart, cycleNumber: Int) -> String {
        switch restart {
        case .alreadyTrained:
            String(
                appLocalized:
                    "Already done in cycle \(cycleNumber). The workout is logged as usual but does not advance the cycle."
            )
        case .makesUpSkip:
            String(appLocalized: "You skipped this day. Training it now makes it up.")
        }
    }

    /// Exercises and working sets of a training day, for example "5 exercises · 15 sets".
    static func formatDaySummary(_ exercises: [PlanExercise]) -> String {
        let sets = exercises.reduce(0) { $0 + $1.sets }
        return "\(formatExerciseCount(exercises.count)) · \(formatSetCount(sets))"
    }

    /// Sets, repetitions, rest and warm-up sets, for example "3×8–12 · 90 s".
    /// Takes the rest from `exercises` if the plan sets none.
    static func formatPlanExercise(_ exercise: PlanExercise, exercises: [Exercise]) -> String {
        var parts = [
            "\(exercise.sets)×\(formatRepRange(exercise.repRange))",
            "\(exercises.restSeconds(of: exercise)) s",
        ]
        if exercise.warmUpSets > 0 {
            parts.append(String(appLocalized: "Warm-up sets: \(exercise.warmUpSets)"))
        }
        return parts.joined(separator: " · ")
    }

    static func formatSetCount(_ count: Int) -> String {
        count == 1
            ? String(appLocalized: "1 set")
            : String(appLocalized: "\(count) sets")
    }

    /// Maps the stored English equipment labels to localized names while preserving custom labels.
    static func localizedEquipment(_ raw: String) -> String {
        switch raw {
        case "Barbell": return String(appLocalized: "Barbell")
        case "Dumbbell": return String(appLocalized: "Dumbbell")
        case "Cable": return String(appLocalized: "Cable")
        case "Machine": return String(appLocalized: "Machine")
        case "Pull-Up Bar": return String(appLocalized: "Pull-Up Bar")
        case "Dip Station": return String(appLocalized: "Dip Station")
        case "Dip Belt": return String(appLocalized: "Dip Belt")
        case "Kettlebell": return String(appLocalized: "Kettlebell")
        case "Smith Machine": return String(appLocalized: "Smith Machine")
        case "Plate Machine": return String(appLocalized: "Plate Machine")
        case "Resistance Band": return String(appLocalized: "Resistance Band")
        case "Bodyweight": return String(appLocalized: "Bodyweight")
        default: return raw
        }
    }

    /// The user's name of the variant, or its equipment without one.
    static func variantName(_ variant: Variant) -> String {
        variant.name ?? localizedEquipment(variant.equipment)
    }

    /// Like `variantName`, but a name is followed by the equipment.
    static func variantDescription(_ variant: Variant) -> String {
        let equipment = localizedEquipment(variant.equipment)
        return variant.name.map { "\($0) · \(equipment)" } ?? equipment
    }

    /// Maps the stored English muscle group names to localized names while preserving custom labels.
    static func localizedMuscle(_ raw: String) -> String {
        switch raw {
        case "Chest": return String(appLocalized: "Chest")
        case "Back": return String(appLocalized: "Back")
        case "Triceps": return String(appLocalized: "Triceps")
        case "Biceps": return String(appLocalized: "Biceps")
        case "Front Delts": return String(appLocalized: "Front Delts")
        case "Side Delts": return String(appLocalized: "Side Delts")
        case "Rear Delts": return String(appLocalized: "Rear Delts")
        case "Traps": return String(appLocalized: "Traps")
        case "Forearms": return String(appLocalized: "Forearms")
        case "Quads": return String(appLocalized: "Quads")
        case "Hamstrings": return String(appLocalized: "Hamstrings")
        case "Glutes": return String(appLocalized: "Glutes")
        case "Adductors": return String(appLocalized: "Adductors")
        case "Lower Back": return String(appLocalized: "Lower Back")
        case "Calves": return String(appLocalized: "Calves")
        case "Abs": return String(appLocalized: "Abs")
        default: return raw
        }
    }

    static func localizedMusclesJoined(_ muscles: [String]) -> String {
        muscles.map(localizedMuscle).joined(separator: ", ")
    }

    /// Primary muscles and types of equipment, for example "Chest · Cable, Machine".
    static func exerciseDetails(_ exercise: Exercise, variants: [Variant]) -> String {
        let types = EquipmentCatalog.filterOptions(
            used: variants.filter { $0.exerciseId == exercise.id }.map(\.equipment)
        )
        return [
            localizedMusclesJoined(exercise.primaryMuscles),
            types.map(localizedEquipment).joined(separator: ", "),
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    /// The first selected value and the number of further ones, for example "Cable +1".
    static func filterTitle(_ selected: [String], placeholder: String) -> String {
        guard let first = selected.first else { return placeholder }
        return selected.count == 1 ? first : "\(first) +\(selected.count - 1)"
    }

    static func decimalSeparator() -> String {
        effectiveLocale().decimalSeparator ?? "."
    }

    static func currentLanguageIsGerman() -> Bool {
        AppLocalization.shared.current.code == "de"
    }
}

/// Color tokens maintaining WCAG 2.2 AA (≥ 4.5:1) contrast in Light, Dark, and High Contrast modes.
enum AppTheme {
    static let completedRowLight = Color(red: 0.87, green: 0.96, blue: 0.89)
    static let completedRowDark = Color(red: 0.08, green: 0.25, blue: 0.13)
    static let completedTextLight = Color(red: 0.08, green: 0.36, blue: 0.16)
    static let completedTextDark = Color(red: 0.54, green: 0.91, blue: 0.63)

    static let warningBackgroundLight = Color(red: 1.0, green: 0.95, blue: 0.84)
    static let warningBackgroundDark = Color(red: 0.28, green: 0.20, blue: 0.05)
    static let warningTextLight = Color(red: 0.45, green: 0.28, blue: 0.02)
    static let warningTextDark = Color(red: 0.98, green: 0.78, blue: 0.38)

    /// Solid green behind white text (≥ 6:1) for a running rest and a finished workout.
    static let solidGreen = Color(red: 0.07, green: 0.42, blue: 0.18)

    /// Colors of the figure with the trained muscles. Primary muscles use the accent color.
    static func secondaryMuscle(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.23, green: 0.48, blue: 0.80) : Color(red: 0.56, green: 0.74, blue: 0.97)
    }

    static func idleMuscle(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.42, green: 0.44, blue: 0.49) : Color(red: 0.80, green: 0.82, blue: 0.85)
    }

    static func figure(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.28, green: 0.29, blue: 0.33) : Color(red: 0.90, green: 0.91, blue: 0.93)
    }

    static func completedRowBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? completedRowDark : completedRowLight
    }

    static func completedAccentText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? completedTextDark : completedTextLight
    }

    static func warningBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? warningBackgroundDark : warningBackgroundLight
    }

    static func warningText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? warningTextDark : warningTextLight
    }
}
