import SwiftUI
import SwiftData

/// An in-memory drill entry, kept separate from SwiftData until the session is saved.
struct DraftDrill: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var metric: DrillMetric
    var attempts: Int
    var successes: Int = 0
    var value: Double = 0
    var value2: Double = 0
    var dose: String = ""
    var tempo: String = ""
    var restSeconds: Int = 0
    var pair: String = ""
    /// Draft only: last time's result and the suggested weight.
    var hint: String = ""
    /// Draft only: when the current rest period ends.
    var restEnd: Date?
    var notes: String = ""
    var targetAttempts: Int
    /// Make/miss taps from this editing session (true = make), so Undo reverses the last tap exactly.
    var history: [Bool] = []

    mutating func record(make: Bool) {
        attempts += 1
        if make { successes += 1 }
        history.append(make)
    }

    mutating func undo() {
        guard attempts > 0 else { return }
        // With no tap history (an older entry being edited), take off a miss first.
        let wasMake = history.popLast() ?? (successes == attempts)
        attempts -= 1
        if wasMake { successes = max(0, successes - 1) }
        successes = min(successes, attempts)
    }

    /// Marks one set done; past the plan, adds an extra set.
    mutating func completeSet() {
        if successes < attempts { successes += 1 } else { attempts += 1; successes += 1 }
    }

    mutating func undoSet() {
        successes = max(0, successes - 1)
        restEnd = nil
    }

    /// Marks a lift set done and starts the rest timer if more sets remain.
    mutating func completeLiftSet(now: Date = .now) {
        completeSet()
        restEnd = restSeconds > 0 && successes < attempts ? now.addingTimeInterval(TimeInterval(restSeconds)) : nil
    }

    /// Applies a workout item's overrides (sets, reps, tempo, rest, pair label), with sets scaled to the intensity.
    mutating func apply(_ item: Workout.Item, intensity: WorkoutIntensity = .hard) {
        let sets = intensity.scaledSets(item.sets ?? targetAttempts)
        if metric != .makes && metric != .degrees { attempts = sets }
        targetAttempts = sets
        if let reps = item.repsPerSet { value2 = Double(reps) }
        if let tempo = item.tempo { self.tempo = tempo }
        if let rest = item.rest { restSeconds = rest }
        pair = item.pair
    }

    /// Prefills weight from the last logged result for this lift.
    mutating func prefill(from last: DrillResult?, unit: String, intensity: WorkoutIntensity = .hard) {
        guard metric == .lift, let last else { return }
        prefill(lastWeight: last.value, lastSuccesses: last.successes, lastAttempts: last.attempts,
                lastReps: last.value2, unit: unit, intensity: intensity)
    }

    mutating func prefill(lastWeight: Double, lastSuccesses: Int, lastAttempts: Int, lastReps: Double,
                          unit: String, intensity: WorkoutIntensity) {
        let done = lastAttempts > 0 && lastSuccesses >= lastAttempts
        value = intensity.weight(lastWeight: lastWeight, completedAllSets: done, unit: unit)
        let reps = lastReps > 0 ? "\(Int(lastReps))" : "?"
        let load = lastWeight > 0 ? "\(lastWeight.formatted(.number.precision(.fractionLength(0...1)))) \(unit)" : "bodyweight"
        hint = "Last time: \(lastSuccesses)/\(lastAttempts) × \(reps) @ \(load)."
            + intensity.reason(lastWeight: lastWeight, completedAllSets: done, unit: unit)
    }

    init(template: DrillTemplate) {
        name = template.name
        metric = template.metric
        dose = template.dose
        value2 = Double(template.repsPerSet)
        tempo = template.tempo
        restSeconds = template.rest
        targetAttempts = template.defaultAttempts
        switch template.metric {
        case .makes: attempts = 0
        case .degrees: attempts = 1
        default: attempts = template.defaultAttempts
        }
    }

    init(result: DrillResult) {
        name = result.drillName
        metric = result.metric
        attempts = result.attempts
        successes = result.successes
        value = result.value
        value2 = result.value2
        dose = result.dose
        tempo = result.tempo
        restSeconds = result.restSeconds
        pair = result.pair
        notes = result.notes
        targetAttempts = DrillLibrary.template(named: result.drillName)?.defaultAttempts ?? result.attempts
    }
}

/// Logs a new practice session, or edits an existing one.
struct SessionLoggerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private let existing: PracticeSession?
    private let category: PracticeCategory
    @State private var openedAt = Date.now

    @State private var date: Date
    @State private var durationMinutes: Int
    @State private var durationEdited: Bool
    @State private var ballsHit: Int?
    @State private var location: String
    @State private var notes: String
    @State private var rating: Int
    @State private var drills: [DraftDrill]
    @State private var showingPicker = false
    @State private var routineLoaded = false
    @State private var intensity: WorkoutIntensity?
    @State private var isBay = false
    @State private var planDone: [Int] = []
    @State private var launchRows: [LaunchDraft] = []
    @State private var showLaunch = false
    @State private var bayLocationSet = false
    @AppStorage(PlusMembership.key) private var membershipData = Data()
    @Query private var coachDrills: [CoachDrill]
    @Query(sort: \PracticeSession.date, order: .reverse) private var pastSessions: [PracticeSession]
    @AppStorage(WeightUnit.key) private var unit = "lb"

    init(category: PracticeCategory, bay: Bool = false) {
        self.existing = nil
        self.category = bay ? .range : category
        _isBay = State(initialValue: bay)
        _showLaunch = State(initialValue: bay)
        _date = State(initialValue: .now)
        _durationMinutes = State(initialValue: 0)
        _durationEdited = State(initialValue: false)
        _ballsHit = State(initialValue: nil)
        _location = State(initialValue: UserDefaults.standard.string(forKey: "lastLocation") ?? "")
        _notes = State(initialValue: "")
        _rating = State(initialValue: 3)
        _drills = State(initialValue: bay
            ? BayPlan.drills.compactMap { DrillLibrary.template(named: $0) }.map { DraftDrill(template: $0) }
            : [])
    }

    init(existing session: PracticeSession) {
        self.existing = session
        self.category = session.category
        _date = State(initialValue: session.date)
        _durationMinutes = State(initialValue: session.durationMinutes)
        _durationEdited = State(initialValue: true)
        _ballsHit = State(initialValue: session.ballsHit)
        _location = State(initialValue: session.location)
        _notes = State(initialValue: session.notes)
        _rating = State(initialValue: session.rating)
        _intensity = State(initialValue: session.intensity)
        _isBay = State(initialValue: session.isBay)
        _planDone = State(initialValue: session.planDone)
        let rows = session.launchEntries.map(LaunchDraft.init(entry:)).sorted { Gapping.rank($0.club) < Gapping.rank($1.club) }
        _launchRows = State(initialValue: rows)
        _showLaunch = State(initialValue: session.isBay || !rows.isEmpty)
        _drills = State(initialValue: session.sortedDrills.map(DraftDrill.init(result:)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date)
                    TextField("Location (optional)", text: $location)
                    if existing == nil {
                        TimelineView(.periodic(from: openedAt, by: 1)) { context in
                            LabeledContent("Session timer") {
                                Text(elapsedText(at: context.date)).monospacedDigit()
                            }
                        }
                    }
                    Stepper(value: Binding(
                        get: { durationMinutes },
                        set: { durationMinutes = max(0, $0); durationEdited = true }
                    ), in: 0...600, step: 5) {
                        LabeledContent("Duration", value: durationMinutes == 0 && !durationEdited
                                       ? "Uses the timer" : "\(durationMinutes) min")
                    }
                    if category == .range {
                        OptionalIntField(title: "Balls hit", value: $ballsHit)
                    }
                }

                if isBay {
                    Section {
                        Text(BayPricing.note(sessionsAlreadyToday: pastSessions.filter {
                            $0.isBay && $0.persistentModelID != existing?.persistentModelID && Calendar.current.isDate($0.date, inSameDayAs: date)
                        }.count))
                        .font(.subheadline)
                        ForEach(Array(BayPlan.steps.enumerated()), id: \.offset) { index, step in
                            Toggle(isOn: Binding(
                                get: { planDone.contains(index) },
                                set: { on in planDone = on ? planDone + [index] : planDone.filter { $0 != index } }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(step.minutes) min · \(step.title)").font(.subheadline.bold())
                                    Text(step.what).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("60-minute bay plan")
                    }
                }

                if category == .range {
                    Section {
                        if showLaunch {
                            LaunchMonitorEditor(rows: $launchRows)
                        } else {
                            Button {
                                showLaunch = true
                            } label: {
                                Label("Add Launch Monitor Numbers", systemImage: "gauge.with.dots.needle.67percent")
                            }
                        }
                    } header: {
                        Text("Launch monitor")
                    } footer: {
                        if showLaunch { Text("Enter each club's averages from the bay screen.") }
                    }
                }

                Section {
                    ForEach($drills) { $drill in
                        DrillEntryView(drill: $drill)
                    }
                    .onDelete { drills.remove(atOffsets: $0) }
                    .onMove { drills.move(fromOffsets: $0, toOffset: $1) }

                    Button {
                        showingPicker = true
                    } label: {
                        Label("Add Drill", systemImage: "plus.circle.fill")
                    }
                    if category == .mobility {
                        Button {
                            if loadRoutine() == 0 {
                                routineMessage = HipRoutine.names.isEmpty
                                    ? "Star drills in the Hip Mobility Library to build your routine."
                                    : "Your routine is already in this session."
                            }
                        } label: {
                            Label("Load My Hip Routine", systemImage: "star.fill")
                        }
                        if let routineMessage {
                            Text(routineMessage).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    if let intensity {
                        Text("Drills · \(intensity.title)")
                    } else {
                        Text("Drills")
                    }
                } footer: {
                    if drills.isEmpty {
                        Text("Add drills from the library, or create your own. Each one is tracked over time on the Progress tab.")
                    }
                }

                Section("How did it go?") {
                    RatingView(rating: $rating)
                    TextField("Notes: swing thoughts, what worked, what to work on next", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle(existing != nil ? "Edit Session" : isBay ? "Superstore Bay Session" : "New \(category.title) Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.bold()
                }
            }
            .sheet(isPresented: $showingPicker) {
                DrillPickerView(category: category) { template in
                    drills.append(draft(for: template, item: nil))
                } onPickWorkout: { workout, level in
                    intensity = level
                    for item in workout.items where !drills.contains(where: { $0.name == item.drill }) {
                        if let template = DrillLibrary.template(named: item.drill) {
                            drills.append(draft(for: template, item: item, intensity: level))
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(!drills.isEmpty)
        .onAppear {
            // A new bay session is at the member's store.
            if existing == nil && isBay && !bayLocationSet {
                bayLocationSet = true
                let store = PlusMembership.decode(membershipData)?.location ?? ""
                location = store.isEmpty ? PlayersClubPlus.store : store
            }
            // A new mobility session starts with the starred hip routine.
            if existing == nil && category == .mobility && !routineLoaded {
                routineLoaded = true
                _ = loadRoutine()
            }
        }
    }

    @State private var routineMessage: String?

    private func draft(for template: DrillTemplate, item: Workout.Item?,
                       intensity level: WorkoutIntensity = .hard) -> DraftDrill {
        var d = DraftDrill(template: template)
        if let item { d.apply(item, intensity: level) }
        let last = pastSessions
            .filter { $0.persistentModelID != existing?.persistentModelID }
            .lazy.compactMap { $0.drills.first { $0.drillName == template.name && $0.metric == .lift } }
            .first
        d.prefill(from: last, unit: unit, intensity: level)
        return d
    }

    /// Adds every routine drill not already in the session. Returns how many were added.
    private func loadRoutine() -> Int {
        var added = 0
        for name in HipRoutine.names where !drills.contains(where: { $0.name == name }) {
            if let template = DrillLibrary.template(named: name)
                ?? coachDrills.first(where: { $0.name == name })?.template {
                drills.append(DraftDrill(template: template))
                added += 1
            }
        }
        return added
    }

    private func elapsedText(at now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(openedAt))
        return String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }

    private func save() {
        let session = existing ?? PracticeSession(date: date, category: category)
        if existing == nil {
            context.insert(session)
        }
        session.date = date
        session.durationMinutes = durationEdited || durationMinutes > 0
            ? durationMinutes
            : max(1, Int((Date.now.timeIntervalSince(openedAt) / 60).rounded()))
        session.ballsHit = category == .range ? ballsHit : nil
        session.location = location.trimmingCharacters(in: .whitespaces)
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        session.rating = rating
        if let intensity { session.intensity = intensity }
        session.isBay = isBay
        session.planDone = planDone.sorted()
        for old in session.launchEntries { context.delete(old) }
        session.launchEntries = []
        for row in launchRows where row.hasNumbers {
            let entry = row.makeEntry()
            context.insert(entry)
            entry.session = session
        }

        for old in session.drills { context.delete(old) }
        session.drills = []
        for (index, d) in drills.enumerated() {
            let result = DrillResult(drillName: d.name, metric: d.metric, attempts: d.attempts,
                                     successes: min(d.successes, d.attempts), value: d.value,
                                     notes: d.notes, order: index, value2: d.value2, dose: d.dose,
                                     tempo: d.tempo, restSeconds: d.restSeconds, pair: d.pair)
            context.insert(result)
            result.session = session
        }
        if !session.location.isEmpty {
            UserDefaults.standard.set(session.location, forKey: "lastLocation")
        }
        try? context.save()
        dismiss()
    }
}

/// One drill row in the logger. "Make" and "Miss" are large tap targets for use on the range.
struct DrillEntryView: View {
    @Binding var drill: DraftDrill
    @State private var showNotes = false
    @AppStorage(WeightUnit.key) private var unit = "lb"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if !drill.pair.isEmpty {
                    Text(drill.pair)
                        .font(.caption.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.green.opacity(0.15), in: Capsule())
                }
                Text(drill.name).font(.headline)
                Spacer()
                Text(DrillScoring.summary(metric: drill.metric, attempts: drill.attempts,
                                          successes: drill.successes, value: drill.value,
                                          value2: drill.value2, dose: drill.dose, unit: unit))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            switch drill.metric {
            case .makes:
                makesControls
            case .points, .strokes:
                Stepper(value: $drill.value, in: 0...500, step: 1) {
                    Text("\(drill.metric == .points ? "Points" : "Strokes"): \(Int(drill.value))")
                }
            case .proximity:
                HStack {
                    Text("Avg. distance (ft)")
                    Spacer()
                    TextField("0", value: $drill.value, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 80)
                }
                Stepper("Balls: \(drill.attempts)", value: $drill.attempts, in: 0...200)
            case .sets:
                setsControls
            case .lift:
                liftControls
            case .degrees:
                degreeField("Lead hip", value: $drill.value)
                degreeField("Trail hip", value: $drill.value2)
                Text("Seated internal rotation: the shin's angle from vertical. Target about \(Int(HipMobility.target))°.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if showNotes || !drill.notes.isEmpty {
                TextField("Drill notes", text: $drill.notes, axis: .vertical)
                    .font(.subheadline)
            } else {
                Button("Add note") { showNotes = true }
                    .font(.caption)
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }

    private func degreeField(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number.precision(.fractionLength(0)))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 70)
            Text("°")
        }
    }

    @ViewBuilder
    private var liftControls: some View {
        HStack {
            Text("Weight (\(unit), 0 = bodyweight)")
            Spacer()
            TextField("0", value: $drill.value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
        }
        Stepper("Reps per set: \(Int(drill.value2))", value: $drill.value2, in: 0...100, step: 1)
        HStack {
            Text("Tempo")
            Spacer()
            TextField("e.g. 4-0-1-0", text: $drill.tempo)
                .multilineTextAlignment(.trailing)
        }
        Stepper("Rest: \(drill.restSeconds) s", value: $drill.restSeconds, in: 0...600, step: 15)
        ProgressView(value: Double(min(drill.successes, max(drill.attempts, 1))),
                     total: Double(max(drill.attempts, 1)))
        HStack(spacing: 12) {
            Button {
                drill.completeLiftSet()
            } label: {
                Label("Set done (\(drill.successes)/\(drill.attempts))", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)

            Button {
                drill.undoSet()
            } label: {
                Image(systemName: "arrow.uturn.backward").frame(minHeight: 36)
            }
            .buttonStyle(.bordered)
            .disabled(drill.successes == 0)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: drill.successes)
        if let end = drill.restEnd {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = Int(end.timeIntervalSince(context.date).rounded(.up))
                Text(left > 0 ? String(format: "Rest %d:%02d", left / 60, left % 60) : "Rest done: next set")
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(left > 0 ? Color.secondary : Color.green)
            }
        }
        if !drill.hint.isEmpty {
            Text(drill.hint).font(.caption).foregroundStyle(.secondary)
        }
        if !drill.dose.isEmpty {
            Text(drill.dose).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var setsControls: some View {
        ProgressView(value: Double(min(drill.successes, max(drill.attempts, 1))),
                     total: Double(max(drill.attempts, 1)))
        HStack(spacing: 12) {
            Button {
                drill.completeSet()
            } label: {
                Label("Set done (\(drill.successes)/\(drill.attempts))", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)

            Button {
                drill.undoSet()
            } label: {
                Image(systemName: "arrow.uturn.backward").frame(minHeight: 36)
            }
            .buttonStyle(.bordered)
            .disabled(drill.successes == 0)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: drill.successes)
        TextField("Reps or time per set (e.g. 8 per side)", text: $drill.dose)
            .font(.subheadline)
    }

    @ViewBuilder
    private var makesControls: some View {
        if drill.targetAttempts > 0 {
            ProgressView(value: Double(min(drill.attempts, drill.targetAttempts)),
                         total: Double(drill.targetAttempts)) {
                Text("\(drill.attempts) of \(drill.targetAttempts) reps")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        HStack(spacing: 12) {
            Button {
                drill.record(make: false)
            } label: {
                Label("Miss", systemImage: "xmark")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.bordered)
            .tint(.red)

            Button {
                drill.record(make: true)
            } label: {
                Label("Make", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)

            Button {
                drill.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(minHeight: 36)
            }
            .buttonStyle(.bordered)
            .disabled(drill.attempts == 0)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: drill.attempts)
    }
}

struct DrillPickerView: View {
    let category: PracticeCategory
    let onPick: (DrillTemplate) -> Void
    var onPickWorkout: (Workout, WorkoutIntensity) -> Void = { _, _ in }
    @AppStorage(WorkoutIntensity.key) private var intensityRaw = WorkoutIntensity.hard.rawValue

    private var intensity: WorkoutIntensity { WorkoutIntensity(rawValue: intensityRaw) ?? .hard }

    /// Light / Medium / Hard as a three-stop slider.
    private var intensitySlider: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Intensity: \(intensity.title)").font(.subheadline.bold())
            Slider(value: Binding(
                get: { Double(WorkoutIntensity.allCases.firstIndex(of: intensity) ?? 2) },
                set: { intensityRaw = WorkoutIntensity.allCases[Int($0.rounded())].rawValue }
            ), in: 0...2, step: 1)
            .accessibilityValue(intensity.title)
            HStack {
                ForEach(WorkoutIntensity.allCases) { level in
                    Text(level.title)
                    if level != .hard { Spacer() }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            Text(intensity.about).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
    @Environment(\.dismiss) private var dismiss
    @State private var customName = ""
    @State private var customMetric: DrillMetric = .makes
    @State private var customReps = 10
    @Environment(\.modelContext) private var context
    @Query(sort: \CoachDrill.name) private var coachDrills: [CoachDrill]
    @State private var coachName = ""
    @State private var coachCoach = PrimaryCoaches.all[0].name
    @State private var coachSets = 3
    @State private var coachDose = ""
    @State private var coachLink = ""

    var body: some View {
        NavigationStack {
            List {
                if !Workout.workouts(for: category).isEmpty {
                    Section("Workouts") {
                        intensitySlider
                        ForEach(Workout.workouts(for: category)) { workout in
                            Button {
                                onPickWorkout(workout, intensity)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(workout.name).font(.headline).foregroundStyle(.primary)
                                    Text("\(workout.source) · \(workout.items.count) exercises")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if category == .mobility {
                    mobilitySections
                } else if category == .strength {
                    strengthSections
                } else {
                    librarySection
                }
                customSection
            }
            .navigationTitle("Add Drill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func pick(_ template: DrillTemplate) {
        onPick(template)
        dismiss()
    }

    @ViewBuilder
    private var mobilitySections: some View {
        ForEach(CoachGroups.grouped(coachDrills), id: \.coach) { group in
            Section(group.coach) {
                ForEach(CoachVideos.videos(for: group.coach)) { video in
                    Button { pick(video) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(video.name).font(.headline).foregroundStyle(.primary)
                            Text("Video from his channel · as shown in the video").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if group.drills.isEmpty && CoachVideos.videos(for: group.coach).isEmpty {
                    Text("No drills from \(group.coach) yet. Add one below or in the Hip Mobility Library.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(group.drills) { drill in
                    Button { pick(drill.template) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(drill.name).font(.headline).foregroundStyle(.primary)
                            Text(drill.summaryLine).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        Section(StrengthSources.atg) {
            ForEach(DrillLibrary.atgMobility) { template in
                Button { pick(template) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).font(.headline).foregroundStyle(.primary)
                        Text("\(template.dose) · \(template.instructions)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
            }
        }
        Section(HipMobility.generalSource) {
            ForEach(DrillLibrary.mobility) { template in
                Button { pick(template) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).font(.headline).foregroundStyle(.primary)
                        Text("\(template.dose) · \(template.instructions)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
            }
        }
        Section {
            TextField("Drill name, as the coach names it", text: $coachName)
            CoachField(coach: $coachCoach)
            Stepper("Sets: \(coachSets)", value: $coachSets, in: 1...10)
            TextField("Reps or time per set", text: $coachDose)
            TextField("Video link (optional)", text: $coachLink)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
            Button("Save to Library and Add") {
                let drill = CoachDrill(name: coachName.trimmingCharacters(in: .whitespaces),
                                       coach: coachCoach.trimmingCharacters(in: .whitespaces),
                                       sets: coachSets, dose: coachDose, link: coachLink)
                context.insert(drill)
                try? context.save()
                pick(drill.template)
            }
            .disabled(coachName.trimmingCharacters(in: .whitespaces).isEmpty
                      || coachCoach.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text("Add a drill from a coach")
        }
    }

    @ViewBuilder
    private var strengthSections: some View {
        ForEach([StrengthSources.atg, StrengthSources.suggestion], id: \.self) { source in
            Section(source == StrengthSources.suggestion ? "Other lifts" : source) {
                ForEach(DrillLibrary.strength.filter { $0.source == source }) { template in
                    Button { pick(template) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name).font(.headline).foregroundStyle(.primary)
                            Text([template.repsPerSet > 0 ? "\(template.defaultAttempts)×\(template.repsPerSet)" : "", template.dose]
                                    .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    private var librarySection: some View {
        Section("\(category.title) drills") {
            ForEach(DrillLibrary.drills(for: category)) { template in
                Button {
                    onPick(template)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(template.name).font(.headline).foregroundStyle(.primary)
                        Text(template.instructions)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
            }
        }
    }

    private var customSection: some View {
        Section("Custom drill") {
            TextField("Drill name", text: $customName)
            Picker("Scoring", selection: $customMetric) {
                ForEach(DrillMetric.allCases) { Text($0.title).tag($0) }
            }
            Stepper("Reps: \(customReps)", value: $customReps, in: 1...200)
            Button("Add Custom Drill") {
                let name = customName.trimmingCharacters(in: .whitespaces)
                onPick(DrillTemplate(name, category, customMetric, attempts: customReps, "Custom drill"))
                dismiss()
            }
            .disabled(customName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}
