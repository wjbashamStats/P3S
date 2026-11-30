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
    }

    static let all: [Coach] = [
        Coach(name: "The Golf Doc", note: "", link: nil),
        Coach(name: "Dr. Nik Neal", note: "Golf Strong Hit Bombs",
              link: URL(string: "https://www.youtube.com/@GolfStrongHitBombsOfficial")),
        Coach(name: "Dr. Steven Sayhoun", note: "", link: nil),
    ]

    static func coach(named name: String) -> Coach? { all.first { $0.name == name } }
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
