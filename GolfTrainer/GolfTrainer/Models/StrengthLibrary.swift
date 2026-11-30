import Foundation

/// Where strength and ATG content comes from. Every library item names its source.
enum StrengthSources {
    static let atg = "ATG (Ben Patrick)"
    static let poliquin = "Charles Poliquin"
    static let suggestion = "Exercise suggestion"

    static let links: [(title: String, url: URL)] = [
        ("German Volume Training, with Poliquin quoted (BarBend)", "https://barbend.com/german-volume-training/"),
        ("10 sets of 10: Poliquin's program (Experience Life)", "https://experiencelife.lifetime.life/article/10-sets-10-reps/"),
        ("Knee Ability Zero, Basics & Pro (Ben Patrick's Substack)", "https://kneesovertoesguy.substack.com/p/knee-ability-zero-basics-and-pro"),
        ("Knees Over Toes exercise list with ATG standards (A1 Athlete)", "https://a1athlete.com/knees-over-toes-exercises/"),
        ("Ben Patrick's mobility checklist (BoxLife)", "https://boxlifemagazine.com/ultimate-mobility-checklist-knees-shoulders-spine/"),
        ("ATG Online Coaching", "https://www.atgonlinecoaching.com"),
    ].compactMap { item in URL(string: item.1).map { (title: item.0, url: $0) } }
}

/// The user's weight unit ("lb" or "kg"), shared with `@AppStorage("weightUnit")`.
enum WeightUnit {
    static let key = "weightUnit"
    static var current: String { UserDefaults.standard.string(forKey: key) ?? "lb" }
}

/// Poliquin's rule as quoted in the sources: once every set and rep is completed,
/// add about 5 lb (we use 2.5 kg in kilograms) next workout; otherwise keep the weight.
enum LiftProgression {
    static func step(unit: String) -> Double { unit == "kg" ? 2.5 : 5 }

    static func suggestedWeight(lastWeight: Double, completedAllSets: Bool, unit: String) -> Double {
        guard lastWeight > 0 else { return 0 }
        return completedAllSets ? lastWeight + step(unit: unit) : lastWeight
    }

    static func hint(lastWeight: Double, lastSuccesses: Int, lastAttempts: Int, lastReps: Double, unit: String) -> String {
        let reps = lastReps > 0 ? "\(Int(lastReps))" : "?"
        let load = lastWeight > 0 ? "\(lastWeight.formatted(.number.precision(.fractionLength(0...1)))) \(unit)" : "bodyweight"
        var text = "Last time: \(lastSuccesses)/\(lastAttempts) × \(reps) @ \(load)."
        if lastWeight > 0 {
            let done = lastAttempts > 0 && lastSuccesses >= lastAttempts
            text += done
                ? " Every set done, so +\(step(unit: unit).formatted()) \(unit) (Poliquin's rule)."
                : " Same weight until you complete every set."
        }
        return text
    }
}

/// Workout intensity. Hard is the workout as written; Medium and Light trim sets (and Light trims load).
/// Reps, tempo and rest stay as prescribed.
enum WorkoutIntensity: String, CaseIterable, Identifiable {
    case light, medium, hard

    static let key = "workoutIntensity"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .medium: return "Medium"
        case .hard: return "Hard"
        }
    }

    var about: String {
        switch self {
        case .light: return "About half the sets, at about 90% of last time's weight. For recovery days and tournament weeks."
        case .medium: return "About three-quarters of the sets, at last time's weight."
        case .hard: return "The workout as written. If you completed every set last time, the weight goes up (Poliquin's rule)."
        }
    }

    var setsFactor: Double {
        switch self {
        case .light: return 0.5
        case .medium: return 0.75
        case .hard: return 1
        }
    }

    func scaledSets(_ sets: Int) -> Int {
        max(1, Int((Double(sets) * setsFactor).rounded()))
    }

    /// Suggested weight from last time's result at this intensity.
    func weight(lastWeight: Double, completedAllSets: Bool, unit: String) -> Double {
        guard lastWeight > 0 else { return 0 }
        switch self {
        case .light:
            let step = LiftProgression.step(unit: unit)
            return max(step, ((lastWeight * 0.9) / step).rounded() * step)
        case .medium:
            return lastWeight
        case .hard:
            return LiftProgression.suggestedWeight(lastWeight: lastWeight, completedAllSets: completedAllSets, unit: unit)
        }
    }

    /// The part of the hint that explains the suggested weight.
    func reason(lastWeight: Double, completedAllSets: Bool, unit: String) -> String {
        guard lastWeight > 0 else { return "" }
        switch self {
        case .light: return " Light: about 90% of that."
        case .medium: return " Medium: same weight."
        case .hard:
            return completedAllSets
                ? " Every set done, so +\(LiftProgression.step(unit: unit).formatted()) \(unit) (Poliquin's rule)."
                : " Same weight until you complete every set."
        }
    }
}

/// A preset that loads several exercises at once. `pair` is the A1/A2 label.
struct Workout: Identifiable, Hashable {
    struct Item: Hashable {
        let drill: String
        var pair: String = ""
        var sets: Int? = nil
        var repsPerSet: Int? = nil
        var tempo: String? = nil
        var rest: Int? = nil
    }

    let name: String
    let source: String
    let category: PracticeCategory
    let about: String
    let items: [Item]
    var id: String { name }

    static let gvtTempo = "4 s down · no pause · up fast"

    static let all: [Workout] = [
        Workout(name: "German Volume Training: Lower (10×6)", source: StrengthSources.poliquin, category: .strength,
                about: "10 sets of 6, one exercise at a time, about 90 s rest. Start with a weight you could lift for about 12 reps. When you complete every set and rep, add about 5 lb next time. Poliquin advised running GVT only once or twice a year; heavy volume like this is best kept away from tournament weeks.",
                items: [Item(drill: "Back Squat", pair: "A", sets: 10, repsPerSet: 6, tempo: gvtTempo, rest: 90),
                        Item(drill: "Romanian Deadlift", pair: "B", sets: 10, repsPerSet: 6, tempo: gvtTempo, rest: 90)]),
        Workout(name: "German Volume Training: Upper (10×10 paired)", source: StrengthSources.poliquin, category: .strength,
                about: "A1/A2: a push paired with a pull, 10 sets of 10, alternating with 90 s rest after each. Start at about 60% of your 1-rep max (a weight you could lift about 20 times). Then B1/B2 for 3 sets of 10–12 with 60 s rest. Add about 5 lb when you complete every set and rep.",
                items: [Item(drill: "Incline Dumbbell Press", pair: "A1", sets: 10, repsPerSet: 10, tempo: gvtTempo, rest: 90),
                        Item(drill: "Chin-Up", pair: "A2", sets: 10, repsPerSet: 10, tempo: gvtTempo, rest: 90),
                        Item(drill: "Push-Up", pair: "B1", sets: 3, repsPerSet: 12, rest: 60),
                        Item(drill: "Cable Row", pair: "B2", sets: 3, repsPerSet: 12, rest: 60)]),
        Workout(name: "ATG Knee Ability flow", source: StrengthSources.atg, category: .strength,
                about: "Ben Patrick's order: backward sled, lower legs, backward step-up, split squat, deep squat, back of the knee, then an active couch stretch. He trains it 3 days a week; hips and core get their own days. Never push through pain above 2–3/10, and regress any exercise to a pain-free level.",
                items: [Item(drill: "Backward Sled Drag"), Item(drill: "Tibialis Raise", sets: 1, repsPerSet: 20),
                        Item(drill: "Knees Over Toes Calf Raise"), Item(drill: "Patrick Step", sets: 1),
                        Item(drill: "Poliquin Step-Up", sets: 1), Item(drill: "ATG Split Squat", sets: 1, repsPerSet: 10),
                        Item(drill: "Nordic Hamstring Curl", sets: 1), Item(drill: "Active Couch Stretch", sets: 1)]),
        Workout(name: "ATG hip day", source: StrengthSources.atg, category: .mobility,
                about: "Hip-focused ATG drills for the off days Ben Patrick sets aside for hips and core.",
                items: [Item(drill: "90/90 Hip Rotation (ATG progression)"), Item(drill: "Weighted Adductor Stretch"),
                        Item(drill: "Hip Flexor Tuck Hold"), Item(drill: "Seated Good Morning", sets: 2, repsPerSet: 10),
                        Item(drill: "Active Couch Stretch")]),
    ]

    static func workouts(for category: PracticeCategory) -> [Workout] { all.filter { $0.category == category } }
}

extension DrillLibrary {
    private static func lift(_ name: String, _ source: String, sets: Int, reps: Int, dose: String = "", _ how: String) -> DrillTemplate {
        DrillTemplate(name, .strength, .lift, attempts: sets, how, dose: dose, source: source, repsPerSet: reps)
    }

    /// Lifts. ATG "standards" are quoted from A1 Athlete's ATG list, which attributes them to Ben Patrick.
    static let strength: [DrillTemplate] = [
        lift("Backward Sled Drag", StrengthSources.atg, sets: 1, reps: 0, dose: "Time or distance. ATG standard: work up to 50% of bodyweight on the sled",
             "Pull the sled walking backward, staying on the balls of your feet. No sled: walk backward, or use a powered-down treadmill. Ben Patrick starts every Knee Ability session with it."),
        lift("Tibialis Raise", StrengthSources.atg, sets: 5, reps: 5, dose: "ATG standard: 5×5 at 25% of bodyweight (tib bar)",
             "Sit with heels on a bench and a tib bar on your feet. Pull your toes up toward your shins, then lower slowly."),
        lift("Standing Tibialis Raise", StrengthSources.atg, sets: 1, reps: 20, dose: "About 20 reps, to a burn",
             "Back against a wall, feet out in front. Pull your toes up toward your knees and lower."),
        lift("Knees Over Toes Calf Raise", StrengthSources.atg, sets: 1, reps: 20, dose: "About 20 reps, single leg",
             "Hands on a wall, knee forward over the toes. Rise up through the ankle and lower with control."),
        lift("Patrick Step", StrengthSources.atg, sets: 2, reps: 15, dose: "Per leg",
             "Stand on a low step on one leg, keep your hips forward and lower the other heel to tap the floor in front, then step back up."),
        lift("Poliquin Step-Up", StrengthSources.atg, sets: 2, reps: 10, dose: "Per leg",
             "A reverse (backward) step-up with the working foot on a slant board or heel wedge, rocking onto the ball of the foot. Named after Charles Poliquin."),
        lift("ATG Split Squat", StrengthSources.atg, sets: 3, reps: 5, dose: "Per leg",
             "Long split stance. Lower until the front knee travels over the toes and the back knee nears the floor, torso upright. It also opens the back hip flexor."),
        lift("Nordic Hamstring Curl", StrengthSources.atg, sets: 3, reps: 5, dose: "Use a band or hands to assist",
             "Kneel with your heels anchored. Lower your body forward as slowly as you can, then push back up. ATG's preferred knee-flexion strength exercise."),
        lift("Reverse Squat", StrengthSources.atg, sets: 2, reps: 20, dose: "ATG standard: 20 reps at 50% of bodyweight",
             "Lie on your back with your feet in a cable strap. Pull your knees to your chest, then lower."),
        lift("Seated Good Morning", StrengthSources.atg, sets: 2, reps: 10, dose: "ATG standard: 10 reps at 50% of bodyweight",
             "Sit astride a bench, legs wide. Hinge forward, bringing your belly toward the bench, then sit tall. Loads the adductors and low back."),
        lift("Back Extension", StrengthSources.atg, sets: 3, reps: 10, dose: "Hold the top 2 s. ATG standard: single-leg with 100% of bodyweight added",
             "On a back extension bench, lower under control and rise to straight, holding the top for 2 seconds."),
        lift("ATG RDL", StrengthSources.atg, sets: 3, reps: 8,
             "Romanian deadlift to slightly beyond parallel, then stand back up. Ben Patrick now pairs RDLs with back extensions."),
        lift("Jefferson Curl", StrengthSources.atg, sets: 2, reps: 8, dose: "Start light: 0–5 kg",
             "Stand on a box. Curl down one vertebra at a time with the weight close to your legs, then roll back up. Ben Patrick now favours RDLs plus back extensions for most people."),
        lift("Back Squat", StrengthSources.suggestion, sets: 10, reps: 6, "Multi-joint lower-body lift for German Volume Training."),
        lift("Romanian Deadlift", StrengthSources.suggestion, sets: 10, reps: 6, "Hip-hinge lift for German Volume Training lower-body days."),
        lift("Incline Dumbbell Press", StrengthSources.suggestion, sets: 10, reps: 10, "Upper-body push, paired with a pull."),
        lift("Chin-Up", StrengthSources.suggestion, sets: 10, reps: 10, "Upper-body pull, paired with a push. Poliquin's GVT guidance includes chin-ups."),
        lift("Push-Up", StrengthSources.suggestion, sets: 3, reps: 12, "Bodyweight push for the B pair."),
        lift("Cable Row", StrengthSources.suggestion, sets: 3, reps: 12, "Horizontal pull for the B pair."),
    ]

    /// ATG hip drills for the Mobility library.
    static let atgMobility: [DrillTemplate] = [
        ("Active Couch Stretch", 2, "30–60 s per side", "Back knee on a pad against a wall with the shin up the wall, front foot forward. Squeeze the back glute, then lift and lower the front knee for an active stretch. Ben Patrick finishes Knee Ability sessions with it."),
        ("90/90 Hip Rotation (ATG progression)", 3, "5 per side", "From 90/90, push the front knee into the ground, lift the hips, then lower slowly with control."),
        ("Weighted Adductor Stretch", 2, "30–60 s", "Sit with your legs wide and use light dumbbells to ease forward into a deeper inner-thigh stretch."),
        ("Hip Flexor Tuck Hold", 3, "Hold up to 30 s", "Seated or hanging, tuck your knees toward your chest and hold. Even a 30-second tuck builds hip flexor strength."),
        ("Side-Lying Back Extension (QL)", 1, "One set to burnout, weekly", "Lie on your side on a back extension bench and lift sideways with your hands at your hips. Targets the quadratus lumborum."),
    ].map { v in
        DrillTemplate(v.0, .mobility, .sets, attempts: v.1, v.3, dose: v.2, source: StrengthSources.atg)
    }
}
