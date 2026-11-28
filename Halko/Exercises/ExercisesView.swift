import HalkoCore
import SwiftData
import SwiftUI

// The Exercises tab: the embedded library and the exercises made on the device, narrowed down by muscles,
// equipment and a search of their names. All of it local: the same offline. With room (the iPhone Duo open), the page
// of the exercise chosen beside the list.
struct ExercisesTab: View {
    var body: some View {
        TabColumns { (chosen: Binding<Exercise?>) in
            ExercisesView(chosen: chosen)
        } detail: { exercise in
            ExerciseView(exercise: exercise)
                // From the progress on the page of an exercise.
                .navigationDestination(for: PastSessionLink.self) { link in
                    PastSessionView(link: link)
                }
        } stack: {
            ExercisesView(chosen: nil)
                .navigationDestination(for: Exercise.self) { exercise in
                    ExerciseView(exercise: exercise)
                }
                .navigationDestination(for: PastSessionLink.self) { link in
                    PastSessionView(link: link)
                }
        }
    }
}

private struct ExercisesView: View {
    // Beside the list, the exercise whose page is shown; nil when a page opens over the list.
    let chosen: Binding<Exercise?>?
    @State private var creating = false

    var body: some View {
        ExerciseBrowser(chosen: chosen) { entry in
            if let chosen {
                ColumnRow(value: entry.exercise, chosen: chosen) {
                    ExerciseListRow(entry: entry)
                }
            } else {
                NavigationLink(value: entry.exercise) {
                    ExerciseListRow(entry: entry)
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Exercises")
        // The title and + stay while searching.
        .searchPresentationToolbarBehavior(.avoidHidingContent)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New exercise", systemImage: "plus") {
                    creating = true
                }
            }
        }
        .sheet(isPresented: $creating) {
            ExerciseEditor(exercise: nil)
        }
    }
}

// The silhouette, the filters, the search and the exercises they keep, each shown by `row`: the Exercises tab, and
// the choice of the exercises to add to a workout.
struct ExerciseBrowser<Row: View>: View {
    // Beside the list (the iPhone Duo open): the exercise shown, the first one kept until one is chosen.
    var chosen: Binding<Exercise?>?
    // Above the list: what choosing does.
    var note: Text?
    @ViewBuilder let row: (ExerciseEntry) -> Row
    @Query(filter: #Predicate<Exercise> { !$0.removed }) private var exercises: [Exercise]
    @State private var catalog = ExerciseCatalog()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let note {
                    note
                        .font(.subheadline)
                        .foregroundStyle(Color(.secondaryText))
                }
                MusclePicker(pick: catalog.filter.pick, cycle: { catalog.filter.cycle($0) }, clear: { catalog.filter.clearPick() }, clearsBeside: true)
                FilterChips(filter: $catalog.filter)
                Text("\(catalog.results.count) exercises")
                    .font(.subheadline)
                    .foregroundStyle(Color(.secondaryText))
                    .padding(.top, 4)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(catalog.results) { entry in
                        row(entry)
                        Divider()
                    }
                }
                if catalog.results.isEmpty {
                    Text("No exercises match.")
                        .foregroundStyle(Color(.secondaryText))
                }
            }
            .padding([.horizontal, .bottom])
        }
        // Always open: folded under the large title, it is crushed to a line with the largest text sizes.
        .searchable(text: $catalog.filter.query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search \(catalog.pool) exercises"))
        // The ✕ inside the field clears the search; scrolling hides the keyboard.
        .background {
            SearchCancelButtonHidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: exercises, initial: true) { _, exercises in
            catalog.show(exercises)
        }
        .onChange(of: catalog.results.first?.id, initial: true) { _, _ in
            if let chosen, chosen.wrappedValue == nil {
                chosen.wrappedValue = catalog.results.first?.exercise
            }
        }
    }
}

// Takes the ✕ button away from beside the search field of the page it is in: the one inside the field is enough. SwiftUI
// has no setting for it, so it is set on the search controller of the page.
private struct SearchCancelButtonHidden: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            hideCancelButton()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            hideCancelButton()
        }

        private func hideCancelButton() {
            let searchController = sequence(first: self as UIViewController, next: \.parent)
                .lazy.compactMap(\.navigationItem.searchController).first
            searchController?.automaticallyShowsCancelButton = false
            searchController?.searchBar.showsCancelButton = false
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {}
}

// The exercises of the list in the alphabetical order of the app's language, and those the filter keeps, worked
// out again when it changes.
@Observable
final class ExerciseCatalog {
    var filter = ExerciseFilter() {
        didSet {
            if filter != oldValue {
                update()
            }
        }
    }

    // The exercises of the muscles and equipment chosen, which the search looks among.
    private(set) var pool = 0
    private(set) var results: [ExerciseEntry] = []
    @ObservationIgnored private var entries: [ExerciseEntry] = []

    func show(_ exercises: [Exercise]) {
        entries = exercises.map(ExerciseEntry.init).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        update()
    }

    private func update() {
        let chosen = entries.filter { filter.chooses($0.exercise) }
        let words = filter.queryWords
        pool = chosen.count
        results = words.isEmpty ? chosen : chosen.filter { entry in
            entry.searchKeys.contains { key in words.allSatisfy { key.contains($0) } }
        }
    }
}

struct ExerciseEntry: Identifiable {
    let exercise: Exercise
    let name: String
    // Its names in the app's language and in English, as the search compares them.
    let searchKeys: [String]

    init(_ exercise: Exercise) {
        self.exercise = exercise
        name = exercise.localizedName
        searchKeys = [name, exercise.name].map(ExerciseFilter.searchKey)
    }

    var id: String {
        exercise.id
    }
}

// The muscle groups, then the equipment at hand, each in a row scrolling sideways.
private struct FilterChips: View {
    @Binding var filter: ExerciseFilter

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ChipRow {
                Toggle("All", isOn: Binding { filter.isAllMuscles } set: { on in
                    if on {
                        filter.choose(nil)
                    }
                })
                ForEach(MuscleGroup.allCases, id: \.self) { group in
                    Toggle(isOn: Binding { filter.group == group } set: { on in filter.choose(on ? group : nil) }) {
                        Text(group.name)
                    }
                }
            }
            Text("Equipment")
                .font(.footnote)
                .foregroundStyle(Color(.secondaryText))
                .padding(.top, 6)
            ChipRow {
                ForEach(Equipment.allCases, id: \.self) { equipment in
                    Toggle(isOn: Binding { filter.equipment.contains(equipment) } set: { on in
                        if on {
                            filter.equipment.insert(equipment)
                        } else {
                            filter.equipment.remove(equipment)
                        }
                    }) {
                        equipment == .bodyOnly ? Text("No equipment") : Text(equipment.name)
                    }
                }
            }
        }
    }
}

private struct ChipRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                content
            }
            .toggleStyle(ChipToggleStyle())
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

// An exercise of the list: its picture, its name, its primary muscles and its equipment; with `chosen`, a mark
// telling whether it is chosen.
struct ExerciseListRow: View {
    @Environment(\.accent) private var accent
    let entry: ExerciseEntry
    var chosen: Bool?

    var body: some View {
        HStack(spacing: 12) {
            ExerciseThumbnail(mediaID: entry.exercise.mediaIDs.first)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.name)
                    .font(.headline)
                Text(verbatim: details)
                    .font(.subheadline)
                    .foregroundStyle(Color(.secondaryText))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ExerciseBadge(exercise: entry.exercise)
            if let chosen {
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(chosen ? accent : Color(.secondaryText))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // "Chest · barbell"
    private var details: String {
        let muscles = entry.exercise.primaryMuscles.map { String(localized: $0.name) }.joined(separator: ", ")
        let equipment = entry.exercise.equipment.map { Equipment.name(of: $0).localizedLowercase }.joined(separator: ", ")
        return [muscles, equipment].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// "your version" on an exercise of the library the user changed, "custom" on one they made.
struct ExerciseBadge: View {
    @Environment(\.accent) private var accent
    let exercise: Exercise

    var body: some View {
        if exercise.source == .custom {
            Tag(Text("custom"), color: Color(.secondaryText))
        } else if exercise.customized {
            Tag(Text("your version"), color: accent)
        }
    }
}
