import Foundation

/// PGA TOUR Superstore Players Club Plus, as listed on the Players Club Plus page: the first
/// practice-bay session each day is free (extra ones 50% off), one free fitting a year
/// ($99 listed value), one free lesson a year ($79 listed value), and 20% off single lessons.
/// Bay price "starts at $29.99" per hour and varies by store, so it's editable.
enum PlayersClubPlus {
    static let fee = 299.99
    static let bayPrice = 29.99
    static let lessonValue = 79.0
    static let fittingValue = 99.0
    static let store = "PGA TOUR Superstore"
}

struct PlusMembership: Codable, Equatable {
    var start: Date
    var location: String = ""
    var fee: Double = PlayersClubPlus.fee
    var bayPrice: Double = PlayersClubPlus.bayPrice
    var lessonUsed = false
    var lessonDate: Date?
    var fittingUsed = false
    var fittingDate: Date?
    var fittingType = ""
    var fittingNotes = ""

    static let key = "plusMembership"

    func renewal(calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .year, value: 1, to: start) ?? start
    }

    static func decode(_ data: Data) -> PlusMembership? {
        guard !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(PlusMembership.self, from: data)
    }

    func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }
}

struct MembershipStats: Equatable {
    var renewal: Date
    var daysLeft: Int
    /// Bay sessions logged in this membership year.
    var sessions: Int
    /// Days with at least one bay session: each one used that day's free session.
    var freeDays: Int
    /// Listed value of the perks used so far.
    var value: Double
    var fee: Double
    /// Perks not used yet, e.g. ["free lesson", "free fitting"].
    var unusedPerks: [String]

    var showsReminder: Bool { daysLeft > 0 && daysLeft <= 60 && !unusedPerks.isEmpty }

    static func compute(_ m: PlusMembership, bayDates: [Date], now: Date = .now, calendar: Calendar = .current) -> MembershipStats {
        let renewal = m.renewal(calendar: calendar)
        let inYear = bayDates.filter { $0 >= m.start && $0 < renewal }
        let freeDays = Set(inYear.map { calendar.startOfDay(for: $0) }).count
        let value = Double(freeDays) * m.bayPrice
            + (m.lessonUsed ? PlayersClubPlus.lessonValue : 0)
            + (m.fittingUsed ? PlayersClubPlus.fittingValue : 0)
        let daysLeft = Int((renewal.timeIntervalSince(now) / 86_400).rounded(.up))
        let unused = [m.lessonUsed ? nil : "free lesson", m.fittingUsed ? nil : "free fitting"].compactMap { $0 }
        return MembershipStats(renewal: renewal, daysLeft: daysLeft, sessions: inYear.count, freeDays: freeDays,
                               value: value, fee: m.fee, unusedPerks: unused)
    }
}

enum BayPricing {
    static func note(sessionsAlreadyToday: Int) -> String {
        sessionsAlreadyToday == 0
            ? "Today's first bay session: free with Players Club Plus."
            : "You've already used today's free session; extra sessions are 50% off with Plus."
    }
}

/// A 60-minute plan for a practice bay.
enum BayPlan {
    struct Step: Hashable {
        let minutes: Int
        let title: String
        let what: String
    }

    static let steps: [Step] = [
        Step(minutes: 5, title: "Warm up", what: "Easy wedges and half swings before the numbers matter."),
        Step(minutes: 15, title: "Gapping", what: "About 5 shots with each club you're checking. Enter the averages from the launch monitor screen."),
        Step(minutes: 20, title: "Target practice", what: "Target Window: change club and target every shot, with your full routine."),
        Step(minutes: 15, title: "Play the course", what: "Play a round you know, driver then the approach club for each hole. Use the bay's course mode if your store has one."),
        Step(minutes: 5, title: "Wrap up", what: "Note one thing that worked and one thing to work on."),
    ]

    /// Drills loaded into a new bay session.
    static let drills = ["Target Window", "Play the Course"]
}

/// One club's launch monitor averages from one session.
struct LaunchReading {
    var date: Date
    var club: String
    var carry: Double?
    var total: Double?
    var clubSpeed: Double?
    var ballSpeed: Double?
}

enum GapFlag: Equatable {
    case none
    /// Under 7 yards to the next club: the two go about the same distance.
    case overlap
    /// Over 20 yards to the next club.
    case hole
    /// Over 20 yards, but a club in between hasn't been measured yet.
    case missing
}

struct GapRow: Identifiable, Equatable {
    var club: String
    var carry: Double
    var total: Double?
    var clubSpeed: Double?
    var ballSpeed: Double?
    /// How many sessions the averages come from.
    var sessions: Int
    var gap: Double?
    var unmeasured: [String]
    var flag: GapFlag
    var id: String { club }
}

enum Gapping {
    static func rank(_ club: String) -> Int { Clubs.all.firstIndex(of: club) ?? 99 }

    static func smash(ballSpeed: Double?, clubSpeed: Double?) -> Double? {
        guard let b = ballSpeed, let c = clubSpeed, b > 0, c > 0 else { return nil }
        return b / c
    }

    /// Per-club averages over each club's most recent `lastN` readings, in bag order, with gaps and flags.
    /// A common rule of thumb is about 10–15 yards between irons; under 7 or over 20 is flagged.
    static func rows(_ readings: [LaunchReading], lastN: Int = 3) -> [GapRow] {
        var byClub: [String: [LaunchReading]] = [:]
        for r in readings.sorted(by: { $0.date > $1.date }) where (r.carry ?? 0) > 0 {
            if byClub[r.club, default: []].count < lastN { byClub[r.club, default: []].append(r) }
        }
        func avg(_ rs: [LaunchReading], _ key: KeyPath<LaunchReading, Double?>) -> Double? {
            let v = rs.compactMap { $0[keyPath: key] }.filter { $0 > 0 }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        var rows = byClub.map { club, rs in
            GapRow(club: club, carry: avg(rs, \.carry) ?? 0, total: avg(rs, \.total), clubSpeed: avg(rs, \.clubSpeed),
                   ballSpeed: avg(rs, \.ballSpeed), sessions: rs.count, gap: nil, unmeasured: [], flag: .none)
        }
        .sorted { rank($0.club) < rank($1.club) }
        for i in rows.indices where i + 1 < rows.count {
            let next = rows[i + 1]
            let gap = rows[i].carry - next.carry
            let lo = rank(rows[i].club) + 1, hi = rank(next.club)
            let between = lo < hi && hi <= Clubs.all.count ? Array(Clubs.all[lo..<hi]).filter { $0 != "Putter" } : []
            rows[i].gap = gap
            rows[i].unmeasured = between
            rows[i].flag = gap < 7 ? .overlap : gap > 20 ? (between.isEmpty ? .hole : .missing) : .none
        }
        return rows
    }
}
