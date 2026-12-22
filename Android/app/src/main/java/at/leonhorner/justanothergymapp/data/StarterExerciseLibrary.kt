package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind

/** Optional starter library of 24 common strength exercises (1:1 port of iOS StarterExerciseLibrary). */
object StarterExerciseLibrary {
    data class Entry(
        val nameEN: String,
        val nameDE: String,
        val descriptionEN: String,
        val descriptionDE: String,
        val primaryMuscles: List<String>,
        val secondaryMuscles: List<String>,
        val defaultEquipment: String,
        val weightKind: WeightKind,
        val defaultStep: Double?,
        val defaultAvailability: GymAvailability,
    )

    val entries: List<Entry> = listOf(
        Entry(
            "Barbell Bench Press", "Bankdrücken (Langhantel)",
            "Lower the bar with control to the mid-chest and press up while keeping shoulder blades retracted.",
            "Stange kontrolliert zur mittleren Brust absenken und mit fixierten Schulterblättern nach oben drücken.",
            listOf("Chest"), listOf("Triceps", "Front Delts"), "Barbell", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Incline Dumbbell Press", "Schrägbankdrücken (Kurzhanteln)",
            "Press dumbbells upward on a 30-degree bench through a full, comfortable range of motion.",
            "Kurzhanteln auf einer 30°-Schrägbank über den vollen, angenehmen Bewegungsumfang nach oben drücken.",
            listOf("Chest"), listOf("Front Delts", "Triceps"), "Dumbbell", WeightKind.absolute, 2.0, GymAvailability.allGyms,
        ),
        Entry(
            "Cable Chest Fly", "Butterfly am Kabelzug",
            "Bring handles together in a wide arc with slightly bent elbows and squeeze briefly at the center.",
            "Griffe mit leicht gebeugten Ellenbogen in einem weiten Bogen zusammenführen und kurz halten.",
            listOf("Chest"), listOf("Front Delts"), "Cable", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Overhead Press", "Schulterdrücken (Langhantel)",
            "Press the barbell straight overhead while bracing your core and keeping ribs stacked over hips.",
            "Langhantel mit angespanntem Rumpf gerade über Kopf drücken, ohne ins Hohlkreuz zu fallen.",
            listOf("Front Delts"), listOf("Side Delts", "Triceps"), "Barbell", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Dumbbell Lateral Raise", "Seitheben (Kurzhanteln)",
            "Raise dumbbells out to shoulder height with soft elbows and lower slowly without swinging.",
            "Kurzhanteln mit leicht gebeugten Ellenbogen bis auf Schulterhöhe anheben und langsam absenken.",
            listOf("Side Delts"), listOf("Traps"), "Dumbbell", WeightKind.absolute, 1.0, GymAvailability.allGyms,
        ),
        Entry(
            "Cable Lateral Raise", "Seitheben am Kabelzug",
            "Lift the cuff slightly forward of the torso for constant tension across the side deltoid.",
            "Manschette leicht vor dem Körper anheben für konstante Spannung auf der seitlichen Schulter.",
            listOf("Side Delts"), emptyList(), "Cable", WeightKind.absolute, 1.25, GymAvailability.allGyms,
        ),
        Entry(
            "Triceps Cable Pushdown", "Trizepsdrücken am Kabelzug",
            "Keep elbows tucked beside the ribs and extend fully downward without shrugging the shoulders.",
            "Ellenbogen nah am Oberkörper halten und Arme vollständig nach unten strecken.",
            listOf("Triceps"), emptyList(), "Cable", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Overhead Cable Triceps Extension", "Überkopf-Trizepsstrecken am Kabel",
            "Brace your torso and extend the forearms overhead to load the long head of the triceps.",
            "Rumpf stabilisieren und Unterarme über Kopf strecken, um den langen Trizepskopf zu treffen.",
            listOf("Triceps"), emptyList(), "Cable", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Pull-Up", "Klimmzüge",
            "Pull your chest toward the bar from a controlled dead hang, lowering smoothly to full extension.",
            "Aus dem kontrollierten Hang mit der Brust Richtung Stange ziehen und sauber ablassen.",
            listOf("Back"), listOf("Biceps", "Rear Delts"), "Pull-Up Bar", WeightKind.bodyweight, null, GymAvailability.allGyms,
        ),
        Entry(
            "Lat Pulldown", "Latzug",
            "Drive elbows down toward the hips while keeping the chest tall and torso steady.",
            "Ellenbogen mit aufrechter Brust Richtung Hüfte ziehen, ohne Schwung aus dem Rücken zu holen.",
            listOf("Back"), listOf("Biceps"), "Cable", WeightKind.absolute, 5.0, GymAvailability.allGyms,
        ),
        Entry(
            "Seated Cable Row", "Rudern sitzend am Kabelzug",
            "Pull the handle toward the lower ribs and pause briefly with shoulder blades squeezed together.",
            "Griff Richtung untere Rippen ziehen und die Schulterblätter hinten kurz zusammenführen.",
            listOf("Back"), listOf("Biceps", "Rear Delts"), "Cable", WeightKind.absolute, 5.0, GymAvailability.allGyms,
        ),
        Entry(
            "Chest-Supported Row", "Brustgestütztes Rudern",
            "Keep your chest glued to the pad and pull elbows back to isolate the upper and mid back.",
            "Brust fest am Polster lassen und Ellenbogen nach hinten ziehen, um den oberen Rücken gezielt zu belasten.",
            listOf("Back"), listOf("Rear Delts", "Biceps"), "Machine", WeightKind.absolute, 2.5, GymAvailability.selectedGyms,
        ),
        Entry(
            "Face Pull", "Face Pulls",
            "Pull the rope toward eye level while externally rotating the shoulders and squeezing rear delts.",
            "Seil auf Augenhöhe ziehen, Schultern nach außen rotieren und hintere Schultern bewusst anspannen.",
            listOf("Rear Delts"), listOf("Back", "Traps"), "Cable", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Dumbbell Biceps Curl", "Bizeps-Curls (Kurzhanteln)",
            "Curl smoothly with elbows stationary beside your sides and control the eccentric phase.",
            "Mit ruhigen Ellenbogen sauber nach oben curlen und die Abwärtsbewegung kontrollieren.",
            listOf("Biceps"), listOf("Forearms"), "Dumbbell", WeightKind.absolute, 1.0, GymAvailability.allGyms,
        ),
        Entry(
            "Hammer Curl", "Hammer-Curls",
            "Keep palms facing each other throughout the curl to train the brachialis and forearms.",
            "Handflächen während der gesamten Bewegung zueinander richten für Bizeps und Unterarme.",
            listOf("Biceps"), listOf("Forearms"), "Dumbbell", WeightKind.absolute, 1.0, GymAvailability.allGyms,
        ),
        Entry(
            "Back Squat", "Kniebeuge (Langhantel)",
            "Sit down between the hips with a braced core, knees tracking toes, and drive smoothly back up.",
            "Mit stabilem Rumpf kontrolliert tief beugen, Knie in Richtung Fußspitzen führen und kräftig aufstehen.",
            listOf("Quads"), listOf("Glutes", "Adductors", "Lower Back"), "Barbell", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Leg Press", "Beinpresse",
            "Lower the sled until knees reach deep flexion without lifting the lower back off the pad.",
            "Schlitten tief absenken, solange der untere Rücken fest am Polster bleibt, dann sauber ausdrücken.",
            listOf("Quads"), listOf("Glutes"), "Machine", WeightKind.absolute, 10.0, GymAvailability.selectedGyms,
        ),
        Entry(
            "Leg Extension", "Beinstrecker",
            "Extend the knees completely, hold briefly at the top, and lower smoothly under control.",
            "Beine vollständig strecken, oben kurz anspannen und kontrolliert wieder absenken.",
            listOf("Quads"), emptyList(), "Machine", WeightKind.absolute, 5.0, GymAvailability.selectedGyms,
        ),
        Entry(
            "Romanian Deadlift", "Rumänisches Kreuzheben",
            "Hinge at the hips with a flat back and soft knees until you feel a strong hamstring stretch.",
            "Hüfte mit geradem Rücken und leicht gebeugten Knien nach hinten schieben bis zur klaren Dehnung.",
            listOf("Hamstrings"), listOf("Glutes", "Lower Back"), "Barbell", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Seated Leg Curl", "Beinbeuger sitzend",
            "Secure the thigh pad firmly and curl heels under the seat through a full controlled range.",
            "Oberschenkelpolster fest einstellen und Fersen kontrolliert unter den Sitz ziehen.",
            listOf("Hamstrings"), emptyList(), "Machine", WeightKind.absolute, 5.0, GymAvailability.selectedGyms,
        ),
        Entry(
            "Hip Thrust", "Hip Thrust",
            "Drive hips upward until torso is level with knees, tucking the pelvis softly at lockout.",
            "Hüfte nach oben drücken bis der Oberkörper waagerecht ist und das Gesäß oben kurz anspannen.",
            listOf("Glutes"), listOf("Hamstrings"), "Barbell", WeightKind.absolute, 5.0, GymAvailability.allGyms,
        ),
        Entry(
            "Standing Calf Raise", "Wadenheben stehend",
            "Pause briefly in the bottom stretch before rising fully onto the balls of the feet.",
            "Unten kurz in der Dehnung pausieren und anschließend vollständig auf die Fußballen drücken.",
            listOf("Calves"), emptyList(), "Machine", WeightKind.absolute, 5.0, GymAvailability.selectedGyms,
        ),
        Entry(
            "Cable Crunch", "Crunches am Kabelzug",
            "Flex the spine downward toward the pelvis while keeping hips fixed directly over the knees.",
            "Wirbelsäule kontrolliert einrollen, während die Hüfte ruhig über den Knien bleibt.",
            listOf("Abs"), emptyList(), "Cable", WeightKind.absolute, 2.5, GymAvailability.allGyms,
        ),
        Entry(
            "Dip", "Dips",
            "Lower shoulders steadily below elbows with a slight forward lean and press back up cleanly.",
            "Mit leicht nach vorne gelehntem Oberkörper kontrolliert absenken und sauber nach oben drücken.",
            listOf("Chest"), listOf("Triceps", "Front Delts"), "Dip Station", WeightKind.bodyweight, null, GymAvailability.allGyms,
        ),
    )

    val allMuscles: List<String> = listOf(
        "Chest", "Back", "Triceps", "Biceps",
        "Front Delts", "Side Delts", "Rear Delts", "Traps", "Forearms",
        "Quads", "Hamstrings", "Glutes", "Adductors", "Lower Back", "Calves", "Abs",
    )

    val standardEquipment: List<String> = listOf(
        "Barbell", "Dumbbell", "Cable", "Machine", "Pull-Up Bar", "Dip Station",
    )

    fun makeSeedData(useGerman: Boolean): Pair<List<Exercise>, List<Variant>> {
        val exercises = mutableListOf<Exercise>()
        val variants = mutableListOf<Variant>()
        for (entry in entries) {
            val ex = Exercise(
                name = if (useGerman) entry.nameDE else entry.nameEN,
                primaryMuscles = entry.primaryMuscles,
                secondaryMuscles = entry.secondaryMuscles,
                description = if (useGerman) entry.descriptionDE else entry.descriptionEN,
            )
            val equipment = if (useGerman) germanEquipment(entry.defaultEquipment) else entry.defaultEquipment
            val variant = Variant(
                exerciseId = ex.id,
                gymAvailability = entry.defaultAvailability,
                gymIds = emptyList(),
                equipment = equipment,
                weightKind = entry.weightKind,
                weightStep = entry.defaultStep,
            )
            exercises.add(ex)
            variants.add(variant)
        }
        return exercises to variants
    }

    private fun germanEquipment(english: String): String = when (english) {
        "Barbell" -> "Langhantel"
        "Dumbbell" -> "Kurzhantel"
        "Cable" -> "Kabelzug"
        "Machine" -> "Maschine"
        "Pull-Up Bar" -> "Klimmzugstange"
        "Dip Station" -> "Dip-Station"
        else -> english
    }
}
