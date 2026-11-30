import Foundation
import SwiftData

/// Hip mobility settings and shared names.
enum HipMobility {
    /// Seated hip internal rotation benchmark golf physical therapists commonly use, in degrees.
    static let target: Double = 45
    static let generalSource = "General golf hip mobility"
}

/// The user's primary mobility sources. Their drills are added by the user from the coaches'
/// own videos and programs (as `CoachDrill`s); the app never invents drills in their name.
enum PrimaryCoaches {
    struct Coach: Hashable {
        let name: String
        let note: String
        let link: URL?
        var guide: URL? = nil
    }

    static let all: [Coach] = [
        Coach(name: "The Golf Doc", note: "", link: nil),
        Coach(name: "Dr. Nik Neal", note: "Golf Strong Hit Bombs",
              link: URL(string: "https://www.youtube.com/@GolfStrongHitBombsOfficial"),
              guide: URL(string: "https://golfstronghitbombsapp.com/free-guide-")),
        Coach(name: "Dr. Steven Sayhoun", note: "", link: nil),
    ]

    static func coach(named name: String) -> Coach? { all.first { $0.name == name } }
}

/// Hip mobility videos from a coach's channel, with their real titles. The exercises, sets and
/// reps are in the videos; the user saves each one under its exercise name (as a `CoachDrill`).
enum CoachVideos {
    static let nikNeal: [DrillTemplate] = [
        ("oUquFlLAah4", "This CHANGED my hip mobility", "0:52"),
        ("hyK1Qmhx_iY", "Golf Physio Shares How To Save Your Hips", "0:49"),
        ("6iDDNcfsoMA", "Golfers: Do This For Your Hips", "0:27"),
        ("ko8urHCCCzc", "LOAD Your Hip, Don't Sway", "0:19"),
        ("fQ1ih4IxTfg", "Do this to UNLOCK your backswing", "0:56"),
        ("A1gUj7Ar1X8", "This Stretch Feels AMAZING After Golf", "0:26"),
        ("um33DPpfKEw", "Finally a quick and easy golf warm up", "0:22"),
        ("oAOoAPdq3LI", "You'll LOVE this exercise (mobility)", "0:10"),
    ].map { v in
        DrillTemplate(v.1, .mobility, .sets, attempts: 1,
                      "Video from Dr. Nik Neal's channel (\(v.2)). Watch it for the exercise, sets and reps, then tap Save to My Drills to name it and set your sets.",
                      dose: "As shown in the video", source: "Dr. Nik Neal",
                      link: "https://www.youtube.com/watch?v=\(v.0)")
    }

    static let byCoach: [String: [DrillTemplate]] = ["Dr. Nik Neal": nikNeal]

    static func videos(for coach: String) -> [DrillTemplate] { byCoach[coach] ?? [] }
    static var all: [DrillTemplate] { byCoach.values.flatMap { $0 } }
}

/// A mobility drill the user saved from a coach's video or program.
@Model
final class CoachDrill {
    var name: String = ""
    var coach: String = ""
    var sets: Int = 3
    /// Reps or time per set, e.g. "8 per side" or "30 s hold".
    var dose: String = ""
    /// Cues in the coach's own words.
    var cues: String = ""
    var link: String = ""
    var createdAt: Date = Date.now

    init(name: String, coach: String, sets: Int = 3, dose: String = "", cues: String = "", link: String = "") {
        self.name = name
        self.coach = coach
        self.sets = sets
        self.dose = dose
        self.cues = cues
        self.link = link
    }

    var linkURL: URL? {
        let trimmed = link.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed), url.scheme != nil else { return nil }
        return url
    }

    var summaryLine: String {
        [sets > 0 ? "\(sets) sets" : nil, dose.isEmpty ? nil : dose].compactMap { $0 }.joined(separator: " · ")
    }

    var template: DrillTemplate {
        DrillTemplate(name, .mobility, .sets, attempts: max(1, sets),
                      cues.isEmpty ? "Drill from \(coach)" : cues,
                      dose: dose, source: coach, link: link)
    }
}

/// Groups coach drills by coach: primary coaches first (even with no drills yet), then any others.
enum CoachGroups {
    struct Group {
        let coach: String
        let isPrimary: Bool
        let drills: [CoachDrill]
    }

    static func grouped(_ drills: [CoachDrill]) -> [Group] {
        let names = coachOrder(drills.map(\.coach))
        return names.map { name in
            Group(coach: name,
                  isPrimary: PrimaryCoaches.coach(named: name) != nil,
                  drills: drills.filter { $0.coach == name }.sorted { $0.name < $1.name })
        }
    }

    /// Primary coaches in their set order, then other coach names alphabetically.
    static func coachOrder(_ coachNames: [String]) -> [String] {
        let primaries = PrimaryCoaches.all.map(\.name)
        let others = Set(coachNames).subtracting(primaries).sorted()
        return primaries + others
    }
}

/// The starred drills that load automatically into a new Mobility session.
enum HipRoutine {
    static let key = "hipRoutineNames"

    static var names: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func toggled(_ name: String, in names: [String]) -> [String] {
        names.contains(name) ? names.filter { $0 != name } : names + [name]
    }

    static func renamed(_ old: String, to new: String, in names: [String]) -> [String] {
        names.map { $0 == old ? new : $0 }
    }
}
