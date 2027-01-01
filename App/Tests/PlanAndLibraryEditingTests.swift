import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Editing plans and exercises")
@MainActor
struct PlanAndLibraryEditingTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func draft(_ days: TrainingDay...) -> PlanDraft {
        let version = PlanVersion(createdAt: fixedNow, reason: "Start", days: days)
        return PlanDraft(plan: Plan(name: "Sample", versions: [version]), firstDayName: "Day 1")
    }

    private func exercise() -> PlanExercise {
        PlanExercise(exerciseId: UUID(), sets: 3, repRange: RepRange(min: 8, max: 12))
    }

    @Test("Only entered changes count as unsaved")
    func unsavedChanges() {
        let original = draft(TrainingDay(name: "Push"), TrainingDay(name: "Pull"))
        var edited = original
        #expect(!edited.hasChanges(from: original))

        edited.moveDay(at: 0, by: 1)
        #expect(edited.days.map(\.name) == ["Pull", "Push"])
        #expect(edited.hasChanges(from: original))

        edited.moveDay(at: 1, by: -1)
        edited.moveDay(at: 1, by: 1)
        #expect(!edited.hasChanges(from: original))
    }

    @Test("Changing the duration counts as unsaved")
    func durationIsPartOfTheDraft() {
        let original = draft(TrainingDay(name: "Push"))
        #expect(original.durationCycles == nil)

        var edited = original
        edited.durationCycles = 8
        #expect(edited.hasChanges(from: original))
        #expect(!edited.needsNewVersion(comparedTo: original))

        edited.reason = "Shorter block"
        #expect(edited.needsNewVersion(comparedTo: original))
    }

    @Test("Exercises are linked and separated with their neighbor and moved one at a time")
    func supersets() {
        let original = draft(
            TrainingDay(name: "Legs", exercises: [exercise(), exercise(), exercise()])
        )
        let ids = original.days[0].exercises.map(\.exerciseId)
        var edited = original

        edited.toggleSupersetWithNext(at: 1, inDay: 0)
        #expect(edited.days[0].exercises.map(\.supersetGroup) == [nil, 1, 1])

        var moved = edited
        moved.moveExercise(at: 0, later: true, inDay: 0)
        #expect(moved.days[0].exercises.map(\.exerciseId) == [ids[1], ids[2], ids[0]])

        // Dropped at the end of the list, the first partner leaves the superset.
        var dragged = moved
        dragged.moveExercise(from: IndexSet(integer: 0), to: 3, inDay: 0)
        #expect(dragged.days[0].exercises.map(\.exerciseId) == [ids[2], ids[0], ids[1]])
        #expect(dragged.days[0].exercises.map(\.supersetGroup) == [nil, nil, nil])

        edited.toggleSupersetWithNext(at: 1, inDay: 0)
        #expect(!edited.hasChanges(from: original))
    }

    @Test("A removed day comes back with its exercises until the days change again")
    func undoRemovedDay() {
        let first = TrainingDay(name: "Push", exercises: [exercise()])
        var edited = draft(first, TrainingDay(name: "Pull"))

        edited.removeDay(at: 0)
        #expect(edited.days.map(\.name) == ["Pull"])
        #expect(edited.canUndoRemoval)
        #expect(edited.removedDay)

        edited.undoRemoval()
        #expect(edited.days.first == first)
        #expect(!edited.canUndoRemoval)

        edited.removeExercises(at: IndexSet(integer: 0), fromDay: 0)
        #expect(edited.canUndoRemoval)
        #expect(!edited.removedDay)
        edited.days[1].name = "Legs"
        #expect(!edited.canUndoRemoval)
    }

    @Test("Renaming a day trims the name and ignores an empty one")
    func renameDay() {
        var draft = PlanDraft(plan: nil, firstDayName: "Day 1")
        let id = draft.days[0].id

        draft.renameDay(id: id, to: " Push ")
        #expect(draft.days[0].name == "Push")

        draft.renameDay(id: id, to: "  ")
        #expect(draft.days[0].name == "Push")
    }

    @Test("An exercise stays open in the editor when it is moved")
    func exerciseKeySurvivesMoving() {
        func exercise(_ id: UUID) -> PlanExercise {
            PlanExercise(exerciseId: id, sets: 3, repRange: .hypertrophy)
        }
        let (press, row) = (UUID(), UUID())
        var day = TrainingDay(name: "Push", exercises: [press, row, press].map(exercise))
        let keys = day.exercises.indices.map { PlanEditorExerciseKey(day: day, index: $0) }

        day.exercises.swapAt(0, 1)

        #expect(Set(keys).count == 3)
        #expect(PlanEditorExerciseKey(day: day, index: 0) == keys[1])
        #expect(PlanEditorExerciseKey(day: day, index: 1) == keys[0])
    }

    @Test("A day without a name gets its number and an empty reason the fallback")
    func fallbacks() {
        var edited = draft(TrainingDay(name: "Push", exercises: [exercise()]))
        edited.days[0].name = "  "

        let version = edited.version(createdAt: fixedNow, reasonFallback: "Changed") {
            "Day \($0 + 1)"
        }

        #expect(version.reason == "Changed")
        #expect(version.days.map(\.name) == ["Day 1"])
        #expect(version.days[0].exercises == edited.days[0].exercises)
    }

    @Test("Exercises are found by name and by muscle in both languages")
    func search() {
        let row = Exercise(name: "Rudern", primaryMuscles: ["Back"], secondaryMuscles: ["Biceps"])
        let thrust = Exercise(name: "Hip Thrust", primaryMuscles: ["Glutes"])
        let german = ["Back": "Rücken", "Biceps": "Bizeps", "Glutes": "Gesäß"]
        func find(_ query: String) -> [String] {
            ExerciseSearch.filter(
                [row, thrust],
                query: query,
                localizedMuscle: { german[$0] ?? $0 }
            ).map(\.name)
        }

        #expect(find(" ") == ["Hip Thrust", "Rudern"])
        #expect(find("rud") == ["Rudern"])
        #expect(find("rucken") == ["Rudern"])
        #expect(find("bizeps") == ["Rudern"])
        #expect(find("glutes") == ["Hip Thrust"])
        #expect(find("waden").isEmpty)
    }

    @Test("Hyphens do not matter in the search")
    func searchIgnoresHyphens() {
        func finds(_ query: String, _ name: String) -> Bool {
            !ExerciseSearch.filter([Exercise(name: name)], query: query).isEmpty
        }

        for query in ["sit ups", "sit-ups", "situps", "Sit–Ups", "sit-", "sit  up"] {
            #expect(finds(query, "Sit-ups"), "\(query)")
        }
        #expect(finds("pull-up", "Pull Up"))
        #expect(finds("pull-up", "Pullup"))
        #expect(!finds("sit downs", "Sit-ups"))
        #expect(!finds("prow", "Hip Row"))
    }

    @Test("Variants are found without hyphens")
    func variantSearchIgnoresHyphens() {
        let option = VariantOption(id: UUID(), exerciseName: "Sit-ups", equipment: "Dumbbell")

        for query in ["sit ups", "situps dumb", "sit-ups"] {
            #expect(VariantOption.search([option], query: query) == [option], "\(query)")
        }
    }

    @Test("A new exercise is only offered for an unknown name")
    func newExerciseName() {
        let exercises = [Exercise(name: "Rudern")]
        #expect(ExerciseSearch.newExerciseName(for: " Rudern eng ", in: exercises) == "Rudern eng")
        #expect(ExerciseSearch.newExerciseName(for: "rudern", in: exercises) == nil)
        #expect(ExerciseSearch.newExerciseName(for: " ", in: exercises) == nil)
    }

    @Test("Imported muscle groups stay selectable")
    func importedMuscles() {
        #expect(MuscleCatalog.including(["Chest", "Neck", "Neck"]) == MuscleCatalog.all + ["Neck"])
    }

    @Test("Filters offer only what occurs, in the order of the catalog")
    func filterOptions() {
        #expect(
            MuscleCatalog.filterOptions(used: ["Neck", "Biceps", "Chest", "Biceps"])
                == ["Chest", "Biceps", "Neck"]
        )
        #expect(
            EquipmentCatalog.filterOptions(
                used: ["Sled", "Kabelzug", "Machine (Hall 2)", "Machine"]
            ) == ["Machine", "Cable", "Sled"]
        )
    }

    @Test("A filter names the first value and counts the others")
    func filterTitle() {
        #expect(AppFormatting.filterTitle([], placeholder: "Equipment") == "Equipment")
        #expect(AppFormatting.filterTitle(["Cable"], placeholder: "Equipment") == "Cable")
        #expect(
            AppFormatting.filterTitle(["Cable", "Machine", "Sled"], placeholder: "Equipment")
                == "Cable +2"
        )
    }

    @Test("An exercise is listed with its muscles and its equipment")
    func exerciseDetails() {
        let fly = Exercise(name: "Butterfly", primaryMuscles: ["Neck"])
        let variants =
            ["Rope", "Rope (Hall 2)", "Sled"].map {
                Variant(exerciseId: fly.id, equipment: $0)
            } + [Variant(exerciseId: UUID(), equipment: "Belt")]

        #expect(AppFormatting.exerciseDetails(fly, variants: variants) == "Neck · Rope, Sled")
        #expect(
            AppFormatting.exerciseDetails(Exercise(name: "Stretching"), variants: variants).isEmpty
        )
    }

    @Test("Attachments are deleted only after saving or discarding")
    func attachments() {
        var draft = AttachmentDraft(saved: ["old.jpg", "kept.jpg"])
        #expect(!draft.hasChanges)

        draft.remove("old.jpg")
        draft.add("new.jpg")
        draft.add("mistake.jpg")
        draft.remove("mistake.jpg")

        #expect(draft.hasChanges)
        #expect(draft.current == ["kept.jpg", "new.jpg"])
        #expect(draft.obsoleteAfterSaving == ["old.jpg", "mistake.jpg"])
        #expect(draft.obsoleteAfterDiscarding == ["new.jpg", "mistake.jpg"])
    }

    @Test("A photo becomes the main image, another one replaces it, and a second tap clears it")
    func choosesMainImage() {
        var draft = AttachmentDraft(saved: ["a.jpg", "b.jpg"])

        draft.toggleMainImage("a.jpg")
        draft.cropMainImage(ImageCrop(zoom: 2))
        #expect(draft.mainImage == MainImage(filename: "a.jpg", crop: ImageCrop(zoom: 2)))
        #expect(draft.hasChanges)

        draft.toggleMainImage("b.jpg")
        #expect(draft.mainImage == MainImage(filename: "b.jpg"))

        draft.toggleMainImage("b.jpg")
        #expect(draft.mainImage == nil)
        #expect(!draft.hasChanges)
    }

    @Test(
        "Removing the main image clears the choice, removing another photo keeps it",
        arguments: [("a.jpg", nil), ("b.jpg", "a.jpg")]
    )
    func removesMainImage(removed: String, remaining: String?) {
        var draft = AttachmentDraft(
            saved: ["a.jpg", "b.jpg"],
            mainImage: MainImage(filename: "a.jpg")
        )

        draft.remove(removed)

        #expect(draft.mainImage?.filename == remaining)
    }
}
