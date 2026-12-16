import SwiftUI
import SwiftData
import Charts

// MARK: - Membership card

/// Players Club Plus at a glance: perks used, free bay days, value vs the fee, renewal reminder.
struct MembershipCard: View {
    let sessions: [PracticeSession]
    let onStartBay: () -> Void
    @AppStorage(PlusMembership.key) private var membershipData = Data()
    @State private var editing = false

    var body: some View {
        Group {
            if let m = PlusMembership.decode(membershipData) {
                card(m)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PGA TOUR Superstore membership").font(.headline)
                    Text("Add Players Club Plus to track your free daily bay sessions, free lesson and free fitting.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Add Membership") { editing = true }
                        .buttonStyle(.bordered)
                }
            }
        }
        .sheet(isPresented: $editing) { MembershipEditor() }
    }

    private func card(_ m: PlusMembership) -> some View {
        let bayDates = sessions.filter(\.isBay).map(\.date)
        let stats = MembershipStats.compute(m, bayDates: bayDates)
        let today = sessions.filter { $0.isBay && Calendar.current.isDateInToday($0.date) }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text((m.location.isEmpty ? PlayersClubPlus.store : m.location).uppercased())
                        .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text("Players Club Plus").font(.title3.bold())
                }
                Spacer()
                Button("Edit") { editing = true }.buttonStyle(.bordered)
            }
            if stats.showsReminder {
                Text("\(stats.daysLeft) days left to use your \(stats.unusedPerks.joined(separator: " and ")). Renews \(stats.renewal.formatted(date: .abbreviated, time: .omitted)).")
                    .font(.footnote)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            } else if stats.daysLeft <= 0 {
                Text("Your membership year ended \(stats.renewal.formatted(date: .abbreviated, time: .omitted)). Update the start date if you renewed.")
                    .font(.footnote)
            }
            HStack(spacing: 6) {
                perk("Free lesson", used: m.lessonUsed)
                perk("Free fitting", used: m.fittingUsed)
                Text("\(stats.freeDays) free bay day\(stats.freeDays == 1 ? "" : "s")")
                    .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                    .overlay(Capsule().stroke(Color.secondary.opacity(0.3)))
            }
            Text("\(today == 0 ? "Today's bay session is free." : "Today's free session is used; extra sessions are 50% off.") Value so far $\(Int(stats.value.rounded())) of the $\(Int(stats.fee.rounded())) fee.")
                .font(.subheadline)
            Button {
                onStartBay()
            } label: {
                Label("Start Bay Session", systemImage: "figure.golf").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 4)
    }

    private func perk(_ title: String, used: Bool) -> some View {
        Label(title, systemImage: used ? "checkmark.circle.fill" : "circle")
            .font(.caption)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(used ? Color.green.opacity(0.15) : Color.clear, in: Capsule())
            .overlay(Capsule().stroke(used ? Color.clear : Color.secondary.opacity(0.3)))
            .foregroundStyle(used ? Color.green : Color.secondary)
    }
}

struct MembershipEditor: View {
    @AppStorage(PlusMembership.key) private var membershipData = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var m = PlusMembership(start: .now)
    @State private var loaded = false
    @State private var addingLesson = false
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Membership start", selection: $m.start, displayedComponents: .date)
                    TextField("Your store (e.g. Scottsdale)", text: $m.location)
                    LabeledContent("Annual fee ($)") {
                        TextField("", value: $m.fee, format: .number.precision(.fractionLength(2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Your store's bay price ($/hr)") {
                        TextField("", value: $m.bayPrice, format: .number.precision(.fractionLength(2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("Perks as listed by PGA TOUR Superstore: your first practice-bay session each day is free and extra ones are 50% off, plus one free fitting and one free lesson a year and 20% off single lessons. Check your welcome email for your exact terms.")
                }

                Section("Free lesson") {
                    Toggle("Used", isOn: Binding(get: { m.lessonUsed }, set: { m.lessonUsed = $0; if $0 && m.lessonDate == nil { m.lessonDate = .now } }))
                    if m.lessonUsed {
                        DatePicker("Date", selection: Binding(get: { m.lessonDate ?? .now }, set: { m.lessonDate = $0 }), displayedComponents: .date)
                    }
                    Button("Add It to Lessons") {
                        m.lessonUsed = true
                        if m.lessonDate == nil { m.lessonDate = .now }
                        membershipData = m.encoded()
                        addingLesson = true
                    }
                }

                Section("Free fitting") {
                    Toggle("Used", isOn: Binding(get: { m.fittingUsed }, set: { m.fittingUsed = $0; if $0 && m.fittingDate == nil { m.fittingDate = .now } }))
                    if m.fittingUsed {
                        DatePicker("Date", selection: Binding(get: { m.fittingDate ?? .now }, set: { m.fittingDate = $0 }), displayedComponents: .date)
                    }
                    Picker("Fitting for", selection: $m.fittingType) {
                        Text("Not set").tag("")
                        ForEach(["Driver", "Irons", "Putter"], id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Notes: head, shaft, loft, lie, before and after numbers", text: $m.fittingNotes, axis: .vertical)
                        .lineLimit(2...8)
                }

                if PlusMembership.decode(membershipData) != nil {
                    Section {
                        Button("Remove Membership", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .navigationTitle("Players Club Plus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { membershipData = m.encoded(); dismiss() }.bold()
                }
            }
            .onAppear {
                if !loaded, let existing = PlusMembership.decode(membershipData) { m = existing }
                loaded = true
            }
            .sheet(isPresented: $addingLesson, onDismiss: { dismiss() }) {
                LessonEditorView(lesson: nil, format: "PGA TOUR Superstore (free Plus lesson)", date: m.lessonDate)
            }
            .confirmationDialog("Remove your membership?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { membershipData = Data(); dismiss() }
            }
        }
    }
}

// MARK: - Launch monitor entry

/// Editable launch monitor numbers for one club, kept in memory until the session is saved.
struct LaunchDraft: Identifiable, Equatable {
    let id = UUID()
    var club: String
    var shots: Int = 5
    var carry: Double?
    var total: Double?
    var ballSpeed: Double?
    var clubSpeed: Double?
    var launch: Double?
    var spin: Double?
    var offline: Double?

    init(club: String) { self.club = club }

    init(entry: LaunchMonitorEntry) {
        club = entry.club; shots = entry.shots; carry = entry.carry; total = entry.total
        ballSpeed = entry.ballSpeed; clubSpeed = entry.clubSpeed; launch = entry.launch; spin = entry.spin; offline = entry.offline
    }

    var hasNumbers: Bool { [carry, total, ballSpeed, clubSpeed, launch, spin, offline].contains { $0 != nil } }
    var smash: Double? { Gapping.smash(ballSpeed: ballSpeed, clubSpeed: clubSpeed) }

    func makeEntry() -> LaunchMonitorEntry {
        let e = LaunchMonitorEntry(club: club, shots: shots)
        e.carry = carry; e.total = total; e.ballSpeed = ballSpeed; e.clubSpeed = clubSpeed
        e.launch = launch; e.spin = spin; e.offline = offline
        return e
    }
}

/// A number field bound to an optional Double. Leave it empty for "not measured".
struct OptionalDoubleField: View {
    let title: String
    @Binding var value: Double?

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", text: Binding(
                get: { value.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? "" },
                set: { value = Double($0.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }) }
            ))
            .keyboardType(.numbersAndPunctuation)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 90)
        }
    }
}

struct LaunchMonitorEditor: View {
    @Binding var rows: [LaunchDraft]
    @State private var newClub = "Driver"

    var body: some View {
        ForEach($rows) { $row in
            DisclosureGroup {
                Stepper("Shots: \(row.shots)", value: $row.shots, in: 1...50)
                OptionalDoubleField(title: "Carry (yds)", value: $row.carry)
                OptionalDoubleField(title: "Total (yds)", value: $row.total)
                OptionalDoubleField(title: "Ball speed (mph)", value: $row.ballSpeed)
                OptionalDoubleField(title: "Club speed (mph)", value: $row.clubSpeed)
                OptionalDoubleField(title: "Launch (°)", value: $row.launch)
                OptionalDoubleField(title: "Spin (rpm)", value: $row.spin)
                OptionalDoubleField(title: "Offline (+R / −L yds)", value: $row.offline)
            } label: {
                HStack {
                    Text(row.club).font(.headline)
                    Spacer()
                    if let carry = row.carry { Text("\(Int(carry.rounded())) yds").monospacedDigit() }
                    if let smash = row.smash { Text("· \(smash.formatted(.number.precision(.fractionLength(2)))) smash").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .onDelete { rows.remove(atOffsets: $0) }

        let available = Clubs.all.filter { $0 != "Putter" && !rows.map(\.club).contains($0) }
        if !available.isEmpty {
            HStack {
                Picker("Club", selection: $newClub) {
                    ForEach(available, id: \.self) { Text($0).tag($0) }
                }
                Button("Add") {
                    let club = available.contains(newClub) ? newClub : available[0]
                    rows.append(LaunchDraft(club: club))
                    rows.sort { Gapping.rank($0.club) < Gapping.rank($1.club) }
                    newClub = Clubs.all.first { $0 != "Putter" && !rows.map(\.club).contains($0) } ?? newClub
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Read-only table for a saved session.
struct LaunchMonitorTable: View {
    let entries: [LaunchMonitorEntry]

    var body: some View {
        ForEach(entries.sorted { Gapping.rank($0.club) < Gapping.rank($1.club) }) { e in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(e.club).font(.headline)
                    Spacer()
                    Text("\(e.shots) shots").font(.caption).foregroundStyle(.secondary)
                }
                Text(line(e)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private func line(_ e: LaunchMonitorEntry) -> String {
        func n(_ v: Double?, _ unit: String) -> String? { v.map { "\(Int($0.rounded()))\(unit)" } }
        return [n(e.carry, " carry"), n(e.total, " total"), n(e.clubSpeed, " mph club"), n(e.ballSpeed, " mph ball"),
                e.smash.map { "\($0.formatted(.number.precision(.fractionLength(2)))) smash" },
                n(e.launch, "° launch"), n(e.spin, " rpm"), n(e.offline, " yds offline")]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Progress

struct LaunchProgressView: View {
    let sessions: [PracticeSession]
    @AppStorage(PlusMembership.key) private var membershipData = Data()
    @State private var selectedClub: String?

    private var readings: [LaunchReading] {
        sessions.flatMap { s in
            s.launchEntries.map { LaunchReading(date: s.date, club: $0.club, carry: $0.carry, total: $0.total, clubSpeed: $0.clubSpeed, ballSpeed: $0.ballSpeed) }
        }
    }

    var body: some View {
        let rows = Gapping.rows(readings)
        if rows.isEmpty {
            ChartCard(title: "Launch monitor") {
                EmptyChartText("Start a bay session (or any Range session), add launch monitor numbers, and enter each club's averages from the screen. Your gapping chart and club trends show up here.")
            }
        } else {
            content(rows)
        }
    }

    @ViewBuilder
    private func content(_ rows: [GapRow]) -> some View {
        let clubs = rows.map(\.club)
        let club = selectedClub.flatMap { clubs.contains($0) ? $0 : nil } ?? (clubs.contains("Driver") ? "Driver" : clubs[0])
        let membership = PlusMembership.decode(membershipData)
        let stats = membership.map { MembershipStats.compute($0, bayDates: sessions.filter(\.isBay).map(\.date)) }

        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                StatTile(title: "Clubs measured", value: "\(rows.count)", tint: .blue)
                if let driver = rows.first(where: { $0.club == "Driver" }) {
                    StatTile(title: "Driver carry", value: "\(Int(driver.carry.rounded())) yds",
                             caption: driver.clubSpeed.map { "\(Int($0.rounded())) mph club speed" }, tint: .blue)
                }
                StatTile(title: "Bay sessions", value: "\(sessions.filter(\.isBay).count)",
                         caption: stats.map { "\($0.sessions) this membership year" }, tint: .blue)
                if let stats {
                    StatTile(title: "Membership value", value: "$\(Int(stats.value.rounded()))",
                             caption: "of $\(Int(stats.fee.rounded())) fee", tint: .green)
                }
            }

            ChartCard(title: "Gapping: carry by club") {
                GappingBars(rows: rows)
                Text("Average of each club's last 3 sessions. A common rule of thumb is about 10–15 yards between irons; gaps under 7 or over 20 yards are flagged.")
                    .font(.caption2).foregroundStyle(.secondary)
                ForEach(rows.filter { $0.flag == .overlap || $0.flag == .hole }) { r in
                    let next = rows[(rows.firstIndex(of: r) ?? 0) + 1]
                    Label("\(r.club) → \(next.club): \(Int((r.gap ?? 0).rounded())) yds. " + (r.flag == .overlap
                          ? "These go about the same distance; worth asking about at your fitting."
                          : "A big hole; a club in between could help."), systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.red)
                }
                let missing = Array(Set(rows.filter { $0.flag == .missing }.flatMap(\.unmeasured))).sorted { Gapping.rank($0) < Gapping.rank($1) }
                if !missing.isEmpty {
                    Text("Not measured yet: \(missing.joined(separator: ", ")). Add them next bay session to complete the chart.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Picker("Club", selection: Binding(get: { club }, set: { selectedClub = $0 })) {
                ForEach(clubs, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.menu)

            ClubTrendChart(club: club, sessions: sessions)
        }
    }
}

struct GappingBars: View {
    let rows: [GapRow]

    var body: some View {
        let maxValue = (rows.map { $0.total ?? $0.carry }.max() ?? 1) * 1.02
        VStack(spacing: 6) {
            ForEach(rows) { r in
                let warn = r.flag == .overlap || r.flag == .hole
                HStack(spacing: 8) {
                    Text(r.club).font(.footnote).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            if let total = r.total {
                                RoundedRectangle(cornerRadius: 4).fill(Color.blue.opacity(0.25))
                                    .frame(width: geo.size.width * total / maxValue)
                            }
                            RoundedRectangle(cornerRadius: 4).fill(Color.blue)
                                .frame(width: geo.size.width * r.carry / maxValue)
                        }
                    }
                    .frame(height: 18)
                    Text("\(Int(r.carry.rounded()))").font(.footnote.bold().monospacedDigit()).frame(width: 36, alignment: .trailing)
                    Text(r.gap.map { "\(warn ? "⚠ " : "")\(Int($0.rounded()))" } ?? "")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(warn ? Color.red : Color.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct ClubTrendChart: View {
    let club: String
    let sessions: [PracticeSession]

    private struct Point: Identifiable {
        let date: Date
        let series: String
        let value: Double
        var id: String { "\(date.timeIntervalSince1970)-\(series)" }
    }

    var body: some View {
        let entries = sessions.flatMap { s in s.launchEntries.filter { $0.club == club }.map { (s.date, $0) } }
            .sorted { $0.0 < $1.0 }
        let distance = entries.flatMap { date, e in
            [e.carry.map { Point(date: date, series: "Carry", value: $0) },
             e.total.map { Point(date: date, series: "Total", value: $0) }].compactMap { $0 }
        }
        let speed = entries.compactMap { date, e in e.clubSpeed.map { Point(date: date, series: "Club speed", value: $0) } }

        ChartCard(title: "\(club) over time") {
            if distance.isEmpty {
                EmptyChartText("No carry numbers for this club yet.")
            } else {
                Chart(distance) { p in
                    LineMark(x: .value("Date", p.date), y: .value("Yards", p.value))
                        .foregroundStyle(by: .value("Series", p.series))
                    PointMark(x: .value("Date", p.date), y: .value("Yards", p.value))
                        .foregroundStyle(by: .value("Series", p.series))
                }
                .chartForegroundStyleScale(["Carry": Color.blue, "Total": Color.orange])
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 200)
            }
            if speed.count >= 2 {
                Text("Club speed (mph)").font(.subheadline.bold())
                Chart(speed) { p in
                    LineMark(x: .value("Date", p.date), y: .value("mph", p.value)).foregroundStyle(Color.blue)
                    PointMark(x: .value("Date", p.date), y: .value("mph", p.value)).foregroundStyle(Color.blue)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
            }
        }
    }
}
