import Foundation

/// Conversion between stored weights and the unit of a gym.
///
/// Every weight is stored in kilograms, so switching a unit or a gym never touches saved data.
/// A weight entered in pounds is stored as its exact equivalent in kilograms.
extension WeightUnit {
    /// Exact by definition of the international pound.
    public static let kilogramsPerPound = 0.45359237

    /// The unit in which a stored weight was entered. Weights entered in kilograms have at most three
    /// decimals, which the equivalent of a practical weight in pounds never has.
    public static func entryUnit(ofKilograms kilograms: Double) -> WeightUnit {
        let grams = kilograms * 1000
        return abs(grams - grams.rounded()) < 1e-6 ? .kg : .lb
    }

    /// The number to show for a stored weight, for example 176.4 for 80 kg and 175 for 175 lb.
    public func value(fromKilograms kilograms: Double) -> Double {
        switch self {
        case .kg:
            return Self.entryUnit(ofKilograms: kilograms) == .kg
                ? kilograms : Self.rounded(kilograms, decimals: 2)
        case .lb:
            let isConverted = Self.entryUnit(ofKilograms: kilograms) == .kg
            return Self.rounded(kilograms / Self.kilogramsPerPound, decimals: isConverted ? 1 : 2)
        }
    }

    /// The weight to store for a number entered in this unit.
    public func kilograms(fromValue value: Double) -> Double {
        self == .kg ? value : value * Self.kilogramsPerPound
    }

    /// Like `kilograms(fromValue:)`, but returns `original` when the number shown for it was not changed.
    public func kilograms(fromValue value: Double, replacing original: Double?) -> Double {
        if let original, WeightMath.areEqual(self.value(fromKilograms: original), value) {
            return original
        }
        return kilograms(fromValue: value)
    }

    /// Weight steps map to the usual step of the other unit instead of the exact equivalent:
    /// 2.5 kg and 5 lb, 1.25 kg and 2.5 lb.
    public func step(fromKilograms step: Double) -> Double {
        self == .kg ? step : step * 2
    }

    /// Reverses `step(fromKilograms:)`.
    public func kilograms(fromStep step: Double) -> Double {
        self == .kg ? step : step / 2
    }

    private static func rounded(_ value: Double, decimals: Int) -> Double {
        let scale = decimals == 1 ? 10.0 : 100.0
        return (value * scale).rounded() / scale
    }
}

extension Variant {
    /// This variant with step, base weight and fixed weights as numbers in `unit`.
    public func expressed(in unit: WeightUnit) -> Variant {
        guard
            unit != .kg
                || availableWeights?.contains(where: {
                    WeightUnit.entryUnit(ofKilograms: $0) == .lb
                }) == true
        else { return self }
        var result = self
        result.weightStep = weightStep.map(unit.step(fromKilograms:))
        result.baseWeight = baseWeight.map(unit.value(fromKilograms:))
        result.availableWeights = WeightMath.sortedUnique(
            availableWeights?.map(unit.value(fromKilograms:))
        )
        return result
    }

    /// Reverses `expressed(in:)`: this variant has numbers in `unit`, the result has kilograms.
    /// Weights that show the same number as in `original` keep their stored value.
    public func stored(from unit: WeightUnit, original: Variant? = nil) -> Variant {
        var result = self
        result.weightStep = weightStep.map(unit.kilograms(fromStep:))
        result.baseWeight = baseWeight.map {
            unit.kilograms(fromValue: $0, replacing: original?.baseWeight)
        }
        result.availableWeights = availableWeights?.map {
            original?.kilograms(fromValue: $0, in: unit) ?? unit.kilograms(fromValue: $0)
        }
        return result
    }

    /// The weight to store for a number entered or suggested in `unit`. A fixed weight of the other unit
    /// keeps its own value, and so does `original` when the number shown for it was not changed.
    public func kilograms(
        fromValue value: Double,
        in unit: WeightUnit,
        replacing original: Double? = nil
    ) -> Double {
        let fixed = availableWeights?.first {
            WeightUnit.entryUnit(ofKilograms: $0) != unit
                && WeightMath.areEqual(unit.value(fromKilograms: $0), value)
        }
        return unit.kilograms(fromValue: value, replacing: original ?? fixed)
    }

    /// A stored weight as a number in `unit` that can be loaded there. A weight entered in the other unit
    /// moves to the nearest step or fixed weight, so 80 kg counts as 175 lb with a step of 5 lb.
    public func loadableValue(ofKilograms kilograms: Double, in unit: WeightUnit) -> Double {
        let shown = unit.value(fromKilograms: kilograms)
        guard kilograms > 0, WeightUnit.entryUnit(ofKilograms: kilograms) != unit else {
            return shown
        }
        let variant = expressed(in: unit)
        let step = variant.weightStep ?? (unit == .kg ? 0.5 : 1)
        let nearest = WeightMath.roundToNearest(
            target: shown,
            step: step,
            availableWeights: variant.availableWeights
        )
        guard let nearest, nearest > 0 || variant.availableWeights != nil else { return step }
        return nearest
    }

    /// `sets` with weights as loadable numbers in `unit`, for comparisons and suggestions.
    func loadableSets(_ sets: [WorkoutSet], in unit: WeightUnit) -> [WorkoutSet] {
        sets.map { set in
            var result = set
            result.weight = set.weight.map { loadableValue(ofKilograms: $0, in: unit) }
            return result
        }
    }
}

extension GymDataSnapshot {
    /// The unit of the gym, or the default unit without a gym or without an own unit.
    public func weightUnit(forGym gymId: UUID?) -> WeightUnit {
        gyms.first { $0.id == gymId }?.weightUnit ?? weightUnit
    }

    /// The unit all gyms of the variant share, otherwise the default unit.
    public func weightUnit(for variant: Variant) -> WeightUnit {
        guard variant.gymAvailability == .selectedGyms else { return weightUnit }
        let units = Set(
            gyms.filter { variant.gymIds.contains($0.id) }.map { weightUnit(forGym: $0.id) }
        )
        return units.count == 1 ? units.first ?? weightUnit : weightUnit
    }

    /// Converts data of older versions, whose numbers are in `unit`, to kilograms.
    public func convertedToKilograms(from unit: WeightUnit) -> GymDataSnapshot {
        guard unit != .kg else { return self }
        var result = self
        result.gyms = gyms.map { gym in
            var gym = gym
            gym.plateSets = gym.plateSets.map { set in
                let plates = set.plates.map {
                    Plate(weight: unit.kilograms(fromValue: $0.weight), count: $0.count)
                }
                return PlateSet(id: set.id, name: set.name, plates: plates)
            }
            return gym
        }
        result.variants = variants.map { $0.stored(from: unit) }
        for session in result.sessions.indices {
            for exercise in result.sessions[session].exercises.indices {
                for set in result.sessions[session].exercises[exercise].sets.indices {
                    let weight = result.sessions[session].exercises[exercise].sets[set].weight
                    result.sessions[session].exercises[exercise].sets[set].weight = weight.map {
                        unit.kilograms(fromValue: $0)
                    }
                }
            }
        }
        result.bodyWeights = bodyWeights.map { entry in
            var entry = entry
            entry.weight = unit.kilograms(fromValue: entry.weight)
            return entry
        }
        return result
    }

    /// Prepares an import into `existing`: the default unit is only taken over when nothing was logged yet.
    /// Otherwise gyms that followed the incoming default unit keep it as their own.
    public func adaptingWeightUnit(to existing: GymDataSnapshot) -> GymDataSnapshot {
        guard !existing.sessions.isEmpty, existing.weightUnit != weightUnit else { return self }
        var result = self
        result.weightUnit = existing.weightUnit
        for index in result.gyms.indices where result.gyms[index].weightUnit == nil {
            result.gyms[index].weightUnit = weightUnit
        }
        return result
    }
}

extension ProgressionEngine {
    /// Suggestion for training in `unit`. History, result and variant are in kilograms; the rules run on
    /// the numbers of `unit`, so that the suggested weights can be loaded there.
    public static func suggestNextSession(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        history: [[WorkoutSet]],
        unit: WeightUnit,
        trainingBreak: TrainingBreak? = nil,
        options: ProgressionOptions = ProgressionOptions()
    ) -> ProgressionSuggestion {
        var suggestion = suggestNextSession(
            variant: variant.expressed(in: unit),
            repRange: repRange,
            plannedSets: plannedSets,
            history: history.map { variant.loadableSets($0, in: unit) },
            trainingBreak: trainingBreak,
            options: options
        )
        suggestion.workingWeight = suggestion.workingWeight.map {
            variant.kilograms(fromValue: $0, in: unit)
        }
        suggestion.targetWeights = suggestion.targetWeights?.map {
            variant.kilograms(fromValue: $0, in: unit)
        }
        suggestion.resetWeight = suggestion.resetWeight.map {
            variant.kilograms(fromValue: $0, in: unit)
        }
        return suggestion
    }

    /// Working sets of the last session as the start values for training without suggestions. Weights are in
    /// kilograms and can be loaded in `unit`. Sets the last session did not have repeat its last one.
    /// Empty without history.
    public static func repeatLastSession(
        variant: Variant,
        plannedSets: Int,
        history: [[WorkoutSet]],
        unit: WeightUnit
    ) -> [WorkoutSet] {
        let last = history.last { session in session.contains { $0.type == .working } }
        let working = last?.filter { $0.type == .working } ?? []
        guard !working.isEmpty else { return [] }
        return (0..<max(0, plannedSets)).map { index in
            let set = working[min(index, working.count - 1)]
            let weight = set.weight.map {
                variant.kilograms(
                    fromValue: variant.loadableValue(ofKilograms: $0, in: unit),
                    in: unit
                )
            }
            return WorkoutSet(type: .working, weight: weight, reps: set.reps)
        }
    }

    /// Rule 4 for training in `unit`, see `suggestNextSession(variant:repRange:plannedSets:history:unit:)`.
    public static func suggestNextSetWeight(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: [WorkoutSet],
        unit: WeightUnit
    ) -> Double? {
        suggestNextSetWeight(
            variant: variant.expressed(in: unit),
            repRange: repRange,
            currentSessionSets: variant.loadableSets(currentSessionSets, in: unit)
        ).map { variant.kilograms(fromValue: $0, in: unit) }
    }

    /// Rule 4 for the open sets, for training in `unit`. All weights are in kilograms.
    public static func suggestRemainingSets(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: [WorkoutSet],
        plannedSets: [SetTarget],
        unit: WeightUnit
    ) -> [SetTarget]? {
        suggestRemainingSets(
            variant: variant.expressed(in: unit),
            repRange: repRange,
            currentSessionSets: variant.loadableSets(currentSessionSets, in: unit),
            plannedSets: plannedSets.map { planned in
                SetTarget(
                    weight: planned.weight.map { variant.loadableValue(ofKilograms: $0, in: unit) },
                    reps: planned.reps
                )
            }
        )?.map { target in
            SetTarget(
                weight: target.weight.map { variant.kilograms(fromValue: $0, in: unit) },
                reps: target.reps
            )
        }
    }

    /// Warm-up set for training in `unit`. `workingWeight` and the result are in kilograms.
    public static func suggestWarmUpSet(
        workingWeight: Double,
        variant: Variant,
        existingWarmUpCount: Int,
        unit: WeightUnit
    ) -> WarmUpSuggestion {
        var suggestion = suggestWarmUpSet(
            workingWeight: variant.loadableValue(ofKilograms: workingWeight, in: unit),
            variant: variant.expressed(in: unit),
            existingWarmUpCount: existingWarmUpCount
        )
        suggestion.weight = variant.kilograms(fromValue: suggestion.weight, in: unit)
        return suggestion
    }
}
