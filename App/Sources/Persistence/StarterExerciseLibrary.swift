import Foundation
import GymCore

/// Optional starter library of common strength exercises with original English and German copy.
enum StarterExerciseLibrary {
    struct Entry: Sendable {
        let nameEN: String
        let nameDE: String
        let descriptionEN: String
        let descriptionDE: String
        let primaryMuscles: [String]
        let secondaryMuscles: [String]
        let defaultEquipment: String
        let weightKind: WeightKind
        let defaultStep: Double?
        let defaultAvailability: GymAvailability
    }

    static let entries: [Entry] = [
        Entry(
            nameEN: "Barbell Bench Press",
            nameDE: "Bankdrücken (Langhantel)",
            descriptionEN: "Lower the bar with control to the mid-chest and press up while keeping shoulder blades retracted.",
            descriptionDE: "Stange kontrolliert zur mittleren Brust absenken und mit fixierten Schulterblättern nach oben drücken.",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Triceps", "Front Delts"],
            defaultEquipment: "Barbell",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Incline Dumbbell Press",
            nameDE: "Schrägbankdrücken (Kurzhanteln)",
            descriptionEN: "Press dumbbells upward on a 30-degree bench through a full, comfortable range of motion.",
            descriptionDE: "Kurzhanteln auf einer 30°-Schrägbank über den vollen, angenehmen Bewegungsumfang nach oben drücken.",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Front Delts", "Triceps"],
            defaultEquipment: "Dumbbell",
            weightKind: .absolute,
            defaultStep: 2.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Cable Chest Fly",
            nameDE: "Butterfly am Kabelzug",
            descriptionEN: "Bring handles together in a wide arc with slightly bent elbows and squeeze briefly at the center.",
            descriptionDE: "Griffe mit leicht gebeugten Ellenbogen in einem weiten Bogen zusammenführen und kurz halten.",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Front Delts"],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Overhead Press",
            nameDE: "Schulterdrücken (Langhantel)",
            descriptionEN: "Press the barbell straight overhead while bracing your core and keeping ribs stacked over hips.",
            descriptionDE: "Langhantel mit angespanntem Rumpf gerade über Kopf drücken, ohne ins Hohlkreuz zu fallen.",
            primaryMuscles: ["Front Delts"],
            secondaryMuscles: ["Side Delts", "Triceps"],
            defaultEquipment: "Barbell",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Dumbbell Lateral Raise",
            nameDE: "Seitheben (Kurzhanteln)",
            descriptionEN: "Raise dumbbells out to shoulder height with soft elbows and lower slowly without swinging.",
            descriptionDE: "Kurzhanteln mit leicht gebeugten Ellenbogen bis auf Schulterhöhe anheben und langsam absenken.",
            primaryMuscles: ["Side Delts"],
            secondaryMuscles: ["Traps"],
            defaultEquipment: "Dumbbell",
            weightKind: .absolute,
            defaultStep: 1.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Cable Lateral Raise",
            nameDE: "Seitheben am Kabelzug",
            descriptionEN: "Lift the cuff slightly forward of the torso for constant tension across the side deltoid.",
            descriptionDE: "Manschette leicht vor dem Körper anheben für konstante Spannung auf der seitlichen Schulter.",
            primaryMuscles: ["Side Delts"],
            secondaryMuscles: [],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 1.25,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Triceps Cable Pushdown",
            nameDE: "Trizepsdrücken am Kabelzug",
            descriptionEN: "Keep elbows tucked beside the ribs and extend fully downward without shrugging the shoulders.",
            descriptionDE: "Ellenbogen nah am Oberkörper halten und Arme vollständig nach unten strecken.",
            primaryMuscles: ["Triceps"],
            secondaryMuscles: [],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Overhead Cable Triceps Extension",
            nameDE: "Überkopf-Trizepsstrecken am Kabel",
            descriptionEN: "Brace your torso and extend the forearms overhead to load the long head of the triceps.",
            descriptionDE: "Rumpf stabilisieren und Unterarme über Kopf strecken, um den langen Trizepskopf zu treffen.",
            primaryMuscles: ["Triceps"],
            secondaryMuscles: [],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Pull-Up",
            nameDE: "Klimmzüge",
            descriptionEN: "Pull your chest toward the bar from a controlled dead hang, lowering smoothly to full extension.",
            descriptionDE: "Aus dem kontrollierten Hang mit der Brust Richtung Stange ziehen und sauber ablassen.",
            primaryMuscles: ["Back"],
            secondaryMuscles: ["Biceps", "Rear Delts"],
            defaultEquipment: "Pull-Up Bar",
            weightKind: .bodyweight,
            defaultStep: nil,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Lat Pulldown",
            nameDE: "Latzug",
            descriptionEN: "Drive elbows down toward the hips while keeping the chest tall and torso steady.",
            descriptionDE: "Ellenbogen mit aufrechter Brust Richtung Hüfte ziehen, ohne Schwung aus dem Rücken zu holen.",
            primaryMuscles: ["Back"],
            secondaryMuscles: ["Biceps"],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Seated Cable Row",
            nameDE: "Rudern sitzend am Kabelzug",
            descriptionEN: "Pull the handle toward the lower ribs and pause briefly with shoulder blades squeezed together.",
            descriptionDE: "Griff Richtung untere Rippen ziehen und die Schulterblätter hinten kurz zusammenführen.",
            primaryMuscles: ["Back"],
            secondaryMuscles: ["Biceps", "Rear Delts"],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Chest-Supported Row",
            nameDE: "Brustgestütztes Rudern",
            descriptionEN: "Keep your chest glued to the pad and pull elbows back to isolate the upper and mid back.",
            descriptionDE: "Brust fest am Polster lassen und Ellenbogen nach hinten ziehen, um den oberen Rücken gezielt zu belasten.",
            primaryMuscles: ["Back"],
            secondaryMuscles: ["Rear Delts", "Biceps"],
            defaultEquipment: "Machine",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .selectedGyms
        ),
        Entry(
            nameEN: "Face Pull",
            nameDE: "Face Pulls",
            descriptionEN: "Pull the rope toward eye level while externally rotating the shoulders and squeezing rear delts.",
            descriptionDE: "Seil auf Augenhöhe ziehen, Schultern nach außen rotieren und hintere Schultern bewusst anspannen.",
            primaryMuscles: ["Rear Delts"],
            secondaryMuscles: ["Back", "Traps"],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Dumbbell Biceps Curl",
            nameDE: "Bizeps-Curls (Kurzhanteln)",
            descriptionEN: "Curl smoothly with elbows stationary beside your sides and control the eccentric phase.",
            descriptionDE: "Mit ruhigen Ellenbogen sauber nach oben curlen und die Abwärtsbewegung kontrollieren.",
            primaryMuscles: ["Biceps"],
            secondaryMuscles: ["Forearms"],
            defaultEquipment: "Dumbbell",
            weightKind: .absolute,
            defaultStep: 1.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Hammer Curl",
            nameDE: "Hammer-Curls",
            descriptionEN: "Keep palms facing each other throughout the curl to train the brachialis and forearms.",
            descriptionDE: "Handflächen während der gesamten Bewegung zueinander richten für Bizeps und Unterarme.",
            primaryMuscles: ["Biceps"],
            secondaryMuscles: ["Forearms"],
            defaultEquipment: "Dumbbell",
            weightKind: .absolute,
            defaultStep: 1.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Back Squat",
            nameDE: "Kniebeuge (Langhantel)",
            descriptionEN: "Sit down between the hips with a braced core, knees tracking toes, and drive smoothly back up.",
            descriptionDE: "Mit stabilem Rumpf kontrolliert tief beugen, Knie in Richtung Fußspitzen führen und kräftig aufstehen.",
            primaryMuscles: ["Quads"],
            secondaryMuscles: ["Glutes", "Adductors", "Lower Back"],
            defaultEquipment: "Barbell",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Leg Press",
            nameDE: "Beinpresse",
            descriptionEN: "Lower the sled until knees reach deep flexion without lifting the lower back off the pad.",
            descriptionDE: "Schlitten tief absenken, solange der untere Rücken fest am Polster bleibt, dann sauber ausdrücken.",
            primaryMuscles: ["Quads"],
            secondaryMuscles: ["Glutes"],
            defaultEquipment: "Machine",
            weightKind: .absolute,
            defaultStep: 10.0,
            defaultAvailability: .selectedGyms
        ),
        Entry(
            nameEN: "Leg Extension",
            nameDE: "Beinstrecker",
            descriptionEN: "Extend the knees completely, hold briefly at the top, and lower smoothly under control.",
            descriptionDE: "Beine vollständig strecken, oben kurz anspannen und kontrolliert wieder absenken.",
            primaryMuscles: ["Quads"],
            secondaryMuscles: [],
            defaultEquipment: "Machine",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .selectedGyms
        ),
        Entry(
            nameEN: "Romanian Deadlift",
            nameDE: "Rumänisches Kreuzheben",
            descriptionEN: "Hinge at the hips with a flat back and soft knees until you feel a strong hamstring stretch.",
            descriptionDE: "Hüfte mit geradem Rücken und leicht gebeugten Knien nach hinten schieben bis zur klaren Dehnung.",
            primaryMuscles: ["Hamstrings"],
            secondaryMuscles: ["Glutes", "Lower Back"],
            defaultEquipment: "Barbell",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Seated Leg Curl",
            nameDE: "Beinbeuger sitzend",
            descriptionEN: "Secure the thigh pad firmly and curl heels under the seat through a full controlled range.",
            descriptionDE: "Oberschenkelpolster fest einstellen und Fersen kontrolliert unter den Sitz ziehen.",
            primaryMuscles: ["Hamstrings"],
            secondaryMuscles: [],
            defaultEquipment: "Machine",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .selectedGyms
        ),
        Entry(
            nameEN: "Hip Thrust",
            nameDE: "Hip Thrust",
            descriptionEN: "Drive hips upward until torso is level with knees, tucking the pelvis softly at lockout.",
            descriptionDE: "Hüfte nach oben drücken bis der Oberkörper waagerecht ist und das Gesäß oben kurz anspannen.",
            primaryMuscles: ["Glutes"],
            secondaryMuscles: ["Hamstrings"],
            defaultEquipment: "Barbell",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Standing Calf Raise",
            nameDE: "Wadenheben stehend",
            descriptionEN: "Pause briefly in the bottom stretch before rising fully onto the balls of the feet.",
            descriptionDE: "Unten kurz in der Dehnung pausieren und anschließend vollständig auf die Fußballen drücken.",
            primaryMuscles: ["Calves"],
            secondaryMuscles: [],
            defaultEquipment: "Machine",
            weightKind: .absolute,
            defaultStep: 5.0,
            defaultAvailability: .selectedGyms
        ),
        Entry(
            nameEN: "Cable Crunch",
            nameDE: "Crunches am Kabelzug",
            descriptionEN: "Flex the spine downward toward the pelvis while keeping hips fixed directly over the knees.",
            descriptionDE: "Wirbelsäule kontrolliert einrollen, während die Hüfte ruhig über den Knien bleibt.",
            primaryMuscles: ["Abs"],
            secondaryMuscles: [],
            defaultEquipment: "Cable",
            weightKind: .absolute,
            defaultStep: 2.5,
            defaultAvailability: .allGyms
        ),
        Entry(
            nameEN: "Dip",
            nameDE: "Dips",
            descriptionEN: "Lower shoulders steadily below elbows with a slight forward lean and press back up cleanly.",
            descriptionDE: "Mit leicht nach vorne gelehntem Oberkörper kontrolliert absenken und sauber nach oben drücken.",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Triceps", "Front Delts"],
            defaultEquipment: "Dip Station",
            weightKind: .bodyweight,
            defaultStep: nil,
            defaultAvailability: .allGyms
        ),
    ]

    /// Generates `Exercise` and default `Variant` pairs localized to English or German.
    static func makeSeedData(useGerman: Bool) -> (exercises: [Exercise], variants: [Variant]) {
        var exercises: [Exercise] = []
        var variants: [Variant] = []
        for entry in entries {
            let ex = Exercise(
                name: useGerman ? entry.nameDE : entry.nameEN,
                primaryMuscles: entry.primaryMuscles,
                secondaryMuscles: entry.secondaryMuscles,
                description: useGerman ? entry.descriptionDE : entry.descriptionEN
            )
            let equipmentName = useGerman ? germanEquipment(entry.defaultEquipment) : entry.defaultEquipment
            let variant = Variant(
                exerciseId: ex.id,
                gymAvailability: entry.defaultAvailability,
                gymIds: [],
                equipment: equipmentName,
                weightKind: entry.weightKind,
                weightStep: entry.defaultStep
            )
            exercises.append(ex)
            variants.append(variant)
        }
        return (exercises, variants)
    }

    private static func germanEquipment(_ english: String) -> String {
        switch english {
        case "Barbell": return "Langhantel"
        case "Dumbbell": return "Kurzhantel"
        case "Cable": return "Kabelzug"
        case "Machine": return "Maschine"
        case "Pull-Up Bar": return "Klimmzugstange"
        case "Dip Station": return "Dip-Station"
        default: return english
        }
    }
}
