import SwiftUI

/// Poliquin and ATG workouts, ATG exercises with their published standards, and the sources.
struct StrengthLibraryView: View {
    @AppStorage(WeightUnit.key) private var unit = "lb"

    var body: some View {
        List {
            Section {
                Picker("Weight units", selection: $unit) {
                    Text("lb").tag("lb")
                    Text("kg").tag("kg")
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Log weight, reps, tempo and rest. Start a Strength session and load a workout in one tap.")
            }

            Section("Workouts") {
                ForEach(Workout.all) { workout in
                    DisclosureGroup {
                        Text(workout.about).font(.subheadline)
                        ForEach(workout.items, id: \.self) { item in
                            HStack {
                                if !item.pair.isEmpty { Text(item.pair).font(.caption.bold()).foregroundStyle(.secondary) }
                                Text(item.drill)
                                Spacer()
                                if let sets = item.sets, let reps = item.repsPerSet {
                                    Text("\(sets)×\(reps)").monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                            .font(.subheadline)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.name).font(.headline)
                            Text(workout.source).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Poliquin methods in this app") {
                Text("**German Volume Training:** 10 sets of 10 (or 10 of 6 for lower body) with 90 s rest, at about 60% of your 1-rep max. When you complete every set and rep, add about 5 lb next workout. The logger suggests that increase for you.")
                Text("**Paired sets (A1/A2):** alternate a push with a pull, resting between each. Pair labels show on each exercise.")
                Text("**Tempo:** four numbers, read as lowering, pause at the bottom, lifting, pause at the top. 4-0-1-0 means 4 s down, no pause, 1 s up, no pause.")
                Text("Poliquin advised running GVT only once or twice a year. The rest timer starts when you tap Set done.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)

            exerciseSection(StrengthSources.atg, title: StrengthSources.atg,
                            footer: "ATG standards are shown where they're published. Never push through pain above 2–3/10; regress to a pain-free level.")
            exerciseSection(StrengthSources.suggestion, title: "Other lifts",
                            footer: "Multi-joint lifts used in the GVT workouts. The exercise choices are suggestions; Poliquin's guidance is to pick multi-joint lifts and pair a push with a pull.")

            Section("Sources") {
                ForEach(StrengthSources.links, id: \.url) { link in
                    Link(link.title, destination: link.url).font(.subheadline)
                }
            }
        }
        .navigationTitle("Strength")
    }

    private func exerciseSection(_ source: String, title: String, footer: String) -> some View {
        Section {
            ForEach(DrillLibrary.strength.filter { $0.source == source }) { template in
                DisclosureGroup {
                    Text(template.instructions).font(.subheadline)
                    if !template.dose.isEmpty {
                        Text(template.dose).font(.caption).foregroundStyle(.secondary)
                    }
                } label: {
                    HStack {
                        Text(template.name)
                        Spacer()
                        if template.repsPerSet > 0 {
                            Text("\(template.defaultAttempts)×\(template.repsPerSet)")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text(footer)
        }
    }
}
