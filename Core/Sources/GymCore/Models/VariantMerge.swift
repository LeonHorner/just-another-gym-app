import Foundation

extension GymDataSnapshot {
    /// Variants of an exercise that can stand for the same machine: they belong to single gyms, and they have a gym or
    /// a logged workout. Unused variants of the library would only make the list longer.
    public func mergeCandidates(ofExercise exerciseId: UUID) -> [Variant] {
        let usedIds = Set(sessions.flatMap(\.exercises).map(\.variantId))
        return variants.filter {
            $0.exerciseId == exerciseId && $0.gymAvailability == .selectedGyms
                && (!$0.gymIds.isEmpty || usedIds.contains($0.id))
        }
    }

    /// Number of workouts with one of the variants.
    public func workoutCount(ofVariants variantIds: Set<UUID>) -> Int {
        sessions.count { $0.exercises.contains { variantIds.contains($0.variantId) } }
    }

    /// The one of `candidates` that was trained last, otherwise the first one.
    public func lastTrained(of candidates: [Variant]) -> Variant? {
        let last = sessions.sorted { $0.startedAt > $1.startedAt }.lazy
            .flatMap(\.exercises)
            .compactMap { exercise in candidates.first { $0.id == exercise.variantId } }
            .first
        return last ?? candidates.first
    }

    /// The same data with the variants `ids` combined into `keptId`, which stands for one machine afterwards. It gets
    /// the gyms and logged sets of all of them, and what it has not set itself. Its weight steps, base weight and
    /// plates stay. Different machine settings are kept line by line, so that no note is lost.
    ///
    /// Returns nil unless `ids` are at least two variants of one exercise with the same weight kind, because sets of
    /// others are not comparable.
    public func mergingVariants(_ ids: Set<UUID>, into keptId: UUID) -> GymDataSnapshot? {
        let merged = variants.filter { ids.contains($0.id) }
        guard merged.count > 1, merged.count == ids.count,
            var kept = merged.first(where: { $0.id == keptId }),
            merged.allSatisfy({
                $0.exerciseId == kept.exerciseId && $0.weightKind == kept.weightKind
            })
        else { return nil }

        let others = merged.filter { $0.id != keptId }
        for other in others {
            kept.gymIds += other.gymIds.filter { !kept.gymIds.contains($0) }
            if other.gymAvailability == .allGyms { kept.gymAvailability = .allGyms }
            kept.name = kept.name ?? other.name
            kept.setup = kept.setup ?? other.setup
            kept.execution = kept.execution ?? other.execution
            kept.externalVideoURL = kept.externalVideoURL ?? other.externalVideoURL
            var lines = kept.settings.isEmpty ? [] : kept.settings.components(separatedBy: "\n")
            for line in other.settings.components(separatedBy: "\n")
            where !line.isEmpty && !lines.contains(line) {
                lines.append(line)
            }
            kept.settings = lines.joined(separator: "\n")
        }
        if kept.gymAvailability == .allGyms { kept.gymIds = [] }

        var result = self
        let removedIds = ids.subtracting([keptId])
        result.variants = variants.filter { !removedIds.contains($0.id) }
            .map { $0.id == keptId ? kept : $0 }
        for index in result.gyms.indices {
            let assignments = gyms[index].plateSetAssignments
            let own =
                assignments.first { $0.variantId == keptId }
                ?? assignments.first { removedIds.contains($0.variantId) }
            result.gyms[index].plateSetAssignments =
                assignments.filter { !ids.contains($0.variantId) }
            if let own {
                result.gyms[index].plateSetAssignments.append(
                    PlateSetAssignment(variantId: keptId, plateSetId: own.plateSetId)
                )
            }
        }
        for session in result.sessions.indices {
            for exercise in result.sessions[session].exercises.indices
            where removedIds.contains(result.sessions[session].exercises[exercise].variantId) {
                result.sessions[session].exercises[exercise].variantId = keptId
            }
        }
        return result
    }
}
