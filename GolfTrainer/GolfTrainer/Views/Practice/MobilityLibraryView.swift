import SwiftUI
import SwiftData

/// Hip mobility drills: the user's primary coaches first, then a general starter set.
/// Starred drills make up the hip routine that loads into new Mobility sessions.
struct MobilityLibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CoachDrill.name) private var coachDrills: [CoachDrill]
    @State private var routine: [String] = HipRoutine.names
    @State private var editing: CoachDrillEditor.Target?

    var body: some View {
        List {
            Section {
                Text("Your primary sources are \(PrimaryCoaches.all.map(\.name).formatted(.list(type: .and))). Add their drills from their videos or programs: the name they use, sets and reps, their cues and a link. Star drills to build the hip routine that loads when you start a Mobility session.")
                    .font(.subheadline)
                if routine.isEmpty {
                    Text("No routine yet. Tap ☆ on any drill to add it.").foregroundStyle(.secondary)
                } else {
                    LabeledContent("My routine", value: routine.joined(separator: " · "))
                }
            }

            ForEach(CoachGroups.grouped(coachDrills), id: \.coach) { group in
                Section {
                    if group.drills.isEmpty {
                        Text("No drills from \(group.coach) yet.").foregroundStyle(.secondary)
                    }
                    ForEach(group.drills) { drill in
                        row(name: drill.name, detail: drill.summaryLine, cues: drill.cues, link: drill.linkURL)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = .existing(drill) }
                    }
                    .onDelete { offsets in
                        // Saved coach drills only; channel videos below are built in.
                        for i in offsets {
                            let drill = group.drills[i]
                            routine = routine.filter { $0 != drill.name }
                            HipRoutine.names = routine
                            context.delete(drill)
                        }
                    }
                    Button {
                        editing = .new(coach: group.coach)
                    } label: {
                        Label("Add Drill from \(group.coach)", systemImage: "plus")
                    }
                    let videos = CoachVideos.videos(for: group.coach)
                    if !videos.isEmpty {
                        Text("Hip mobility videos from his channel. Watch one, then save its exercise to your drills.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(videos) { video in
                            VStack(alignment: .leading, spacing: 6) {
                                row(name: video.name, detail: video.dose, cues: "",
                                    link: URL(string: video.link))
                                Button("Save to My Drills") { editing = .fromVideo(video) }
                                    .font(.caption)
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                } header: {
                    Text(group.isPrimary ? "\(group.coach) · primary" : group.coach)
                } footer: {
                    if let coach = PrimaryCoaches.coach(named: group.coach), !coach.note.isEmpty || coach.link != nil {
                        HStack {
                            if !coach.note.isEmpty { Text(coach.note) }
                            if let link = coach.link { Link("Channel", destination: link) }
                            if let guide = coach.guide { Link("Free hip mobility guide", destination: guide) }
                        }
                    }
                }
            }

            Section {
                Button {
                    editing = .new(coach: "")
                } label: {
                    Label("Add Drill from Another Coach", systemImage: "person.badge.plus")
                }
            }

            Section {
                ForEach(DrillLibrary.atgMobility) { template in
                    row(name: template.name, detail: template.dose, cues: template.instructions, link: nil)
                }
            } header: {
                Text(StrengthSources.atg)
            } footer: {
                Text("Hip drills from ATG (Knees Over Toes). Ben Patrick trains hips and core on their own days.")
            }

            Section {
                ForEach(DrillLibrary.mobility) { template in
                    row(name: template.name, detail: template.dose, cues: template.instructions, link: nil)
                }
            } header: {
                Text(HipMobility.generalSource)
            } footer: {
                Text("Standard golf hip mobility exercises to start with. These are not from your primary coaches. Move within a pain-free range; if a drill hurts, stop and check with a physical therapist.")
            }
        }
        .navigationTitle("Hip Mobility")
        .sheet(item: $editing) { target in
            CoachDrillEditor(target: target) { oldName, newName in
                if let oldName, oldName != newName {
                    routine = HipRoutine.renamed(oldName, to: newName, in: routine)
                    HipRoutine.names = routine
                }
            }
        }
    }

    private func row(name: String, detail: String, cues: String, link: URL?) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline)
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                if !cues.isEmpty { Text(cues).font(.caption) }
                if let link { Link("Watch", destination: link).font(.caption) }
            }
            Spacer()
            Button {
                routine = HipRoutine.toggled(name, in: routine)
                HipRoutine.names = routine
            } label: {
                Image(systemName: routine.contains(name) ? "star.fill" : "star")
                    .foregroundStyle(.yellow)
                    .font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(routine.contains(name) ? "Remove from my routine" : "Add to my routine")
        }
    }
}

/// A text field for the coach's name, with the primary coaches one tap away.
struct CoachField: View {
    @Binding var coach: String

    var body: some View {
        HStack {
            TextField("Coach", text: $coach)
            Menu {
                ForEach(PrimaryCoaches.all, id: \.self) { c in
                    Button(c.name) { coach = c.name }
                }
            } label: {
                Image(systemName: "person.crop.circle")
            }
        }
    }
}

struct CoachDrillEditor: View {
    enum Target: Identifiable {
        case new(coach: String)
        case existing(CoachDrill)
        /// Saving an exercise from one of a coach's channel videos.
        case fromVideo(DrillTemplate)

        var id: String {
            switch self {
            case .new(let coach): return "new-\(coach)"
            case .fromVideo(let video): return "video-\(video.name)"
            case .existing(let drill): return "\(drill.persistentModelID.hashValue)"
            }
        }
    }

    let target: Target
    /// Called after saving with (old name, new name), so the routine can follow a rename.
    var onSaved: (String?, String) -> Void = { _, _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var coach = ""
    @State private var sets = 3
    @State private var dose = ""
    @State private var cues = ""
    @State private var link = ""

    var body: some View {
        NavigationStack {
            Form {
                if case .fromVideo(let video) = target, let url = URL(string: video.link) {
                    Section {
                        Text("From the video “\(video.name)”. Watch it, then enter the exercise as he names it, with his sets and reps.")
                            .font(.subheadline)
                        Link("Watch the Video", destination: url)
                    }
                }
                Section {
                    TextField("Drill name, as the coach names it", text: $name)
                    CoachField(coach: $coach)
                    Stepper("Sets: \(sets)", value: $sets, in: 1...10)
                    TextField("Reps or time per set (e.g. 8 per side)", text: $dose)
                }
                Section("Cues, in the coach's words") {
                    TextField("What to feel, what to avoid", text: $cues, axis: .vertical).lineLimit(3...8)
                }
                Section("Video link") {
                    TextField("https://… (YouTube, Instagram, program page)", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(isNew ? "Add Coach Drill" : "Edit Drill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                                  || coach.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var isNew: Bool {
        if case .existing = target { return false }
        return true
    }

    private func load() {
        switch target {
        case .new(let c):
            coach = c
        case .fromVideo(let video):
            coach = video.source
            link = video.link
        case .existing(let d):
            name = d.name; coach = d.coach; sets = d.sets; dose = d.dose; cues = d.cues; link = d.link
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let drill: CoachDrill
        var oldName: String?
        switch target {
        case .new, .fromVideo:
            drill = CoachDrill(name: trimmedName, coach: coach)
            context.insert(drill)
        case .existing(let d):
            drill = d
            oldName = d.name
        }
        drill.name = trimmedName
        drill.coach = coach.trimmingCharacters(in: .whitespaces)
        drill.sets = sets
        drill.dose = dose.trimmingCharacters(in: .whitespaces)
        drill.cues = cues.trimmingCharacters(in: .whitespacesAndNewlines)
        drill.link = link.trimmingCharacters(in: .whitespaces)
        try? context.save()
        onSaved(oldName, trimmedName)
        dismiss()
    }
}
