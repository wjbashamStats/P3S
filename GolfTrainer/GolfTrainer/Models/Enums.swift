import SwiftUI

enum PracticeCategory: String, CaseIterable, Identifiable, Codable {
    case range
    case shortGame
    case putting
    case mobility
    case strength

    var id: String { rawValue }

    var title: String {
        switch self {
        case .range: return "Range"
        case .shortGame: return "Short Game"
        case .putting: return "Putting"
        case .mobility: return "Mobility"
        case .strength: return "Strength"
        }
    }

    var systemImage: String {
        switch self {
        case .range: return "figure.golf"
        case .shortGame: return "flag.fill"
        case .putting: return "target"
        case .mobility: return "figure.flexibility"
        case .strength: return "dumbbell"
        }
    }

    var color: Color {
        switch self {
        case .range: return .green
        case .shortGame: return .orange
        case .putting: return .blue
        case .mobility: return Color(red: 0.93, green: 0.63, blue: 0.0)
        case .strength: return Color(red: 0.91, green: 0.48, blue: 0.64)
        }
    }
}

/// How a drill is scored.
enum DrillMetric: String, CaseIterable, Identifiable, Codable {
    /// Successes out of attempts (e.g. 8 of 12 putts holed).
    case makes
    /// A points score where higher is better.
    case points
    /// A stroke count where lower is better (e.g. "Par 18").
    case strokes
    /// Average distance from the target in feet, where lower is better.
    case proximity
    /// Sets completed out of sets planned (mobility work).
    case sets
    /// Hip internal rotation in degrees: `value` is the lead hip, `value2` the trail hip.
    case degrees
    /// Sets × reps × weight: `value` is the weight (0 = bodyweight), `value2` the reps per set.
    case lift

    var id: String { rawValue }

    var title: String {
        switch self {
        case .makes: return "Makes / Attempts"
        case .points: return "Points (higher is better)"
        case .strokes: return "Strokes (lower is better)"
        case .proximity: return "Avg. proximity in ft (lower is better)"
        case .sets: return "Sets completed"
        case .degrees: return "Hip rotation in degrees (lead and trail)"
        case .lift: return "Sets × reps × weight"
        }
    }

    var shortTitle: String {
        switch self {
        case .makes: return "Make %"
        case .points: return "Points"
        case .strokes: return "Strokes"
        case .proximity: return "Avg ft"
        case .sets: return "% of sets"
        case .degrees: return "Degrees"
        case .lift: return "Weight"
        }
    }

    var higherIsBetter: Bool {
        switch self {
        case .makes, .points, .sets, .degrees, .lift: return true
        case .strokes, .proximity: return false
        }
    }
}

enum RoundSource: String, Codable {
    case manual
    case grint

    var title: String {
        switch self {
        case .manual: return "Manual"
        case .grint: return "TheGrint"
        }
    }
}
