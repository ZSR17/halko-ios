import HalkoCore
import SwiftUI

// An exercise of the workout being edited: its picture, name and number of sets, then how its sets are planned and
// its note. `collapsed` while the exercises are being put in order: a compact row. `grip` moves it.
struct ItemEditor<Grip: View>: View {
    @Binding var item: ItemDraft
    let exercise: Exercise?
    let fields: FieldText
    let collapsed: Bool
    let focus: FocusState<EditorField?>.Binding
    let remove: () -> Void
    @ViewBuilder let grip: Grip
    @State private var openSet: UUID?
    @State private var confirmingRemove = false
    // The only set, asked to be deleted: the exercise goes with it, once confirmed.
    @State private var confirmingLastSet: UUID?
    // Once asked, whether a value typed on a set goes to the following ones, by value (kg, reps…): kept while the
    // workout is being edited, asked again the next time.
    @State private var toFollowing: [SetField: Bool] = [:]
    @State private var asking: FollowingQuestion?
    // Fixed reps or a range, as chosen here; nil: as the sets are planned.
    @State private var rangeChosen: Bool?
    // The most reps each set had before fixed reps were chosen, put back with the range.
    @State private var droppedMaxReps: [UUID: Int] = [:]
    @State private var replacing = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.units) private var units
    @ScaledMetric(relativeTo: .body) private var boxHeight: CGFloat = 44

    // A value typed on a set, that the following working sets do not have.
    private struct FollowingQuestion {
        let field: SetField
        let value: Double
        let set: Int
        // The following working sets, in their order.
        let sets: [Int]
    }

    private var type: ExerciseType {
        exercise?.exerciseType ?? .weightReps
    }

    // Not on this device: shown as missing, to be replaced.
    private var name: String {
        exercise?.localizedName ?? String(localized: "Missing exercise")
    }

    // Done one side then the other: reps, times and distances are per side.
    private var perSide: Bool {
        exercise?.unilateral == true && item.bySide != false
    }

    private var stacked: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // With the largest text sizes, the name goes under the picture and the buttons, which would leave it
            // too narrow a column beside them.
            if stacked {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        ExerciseThumbnail(mediaID: exercise?.mediaIDs.first, side: collapsed ? 36 : 44, missing: exercise == nil)
                        Spacer()
                        replaceButton
                        removeButton
                        grip
                    }
                    title
                }
            } else {
                HStack(spacing: 10) {
                    ExerciseThumbnail(mediaID: exercise?.mediaIDs.first, side: collapsed ? 36 : 44, missing: exercise == nil)
                    title
                    replaceButton
                    removeButton
                    grip
                }
            }
            if !collapsed {
                Picker("Entry mode", selection: Binding { item.mode } set: { item.setMode($0) }) {
                    Text("Simple")
                        .tag(ItemMode.simple)
                    Text("Set by set")
                        .tag(ItemMode.perSet)
                }
                .pickerStyle(.segmented)
                if type.metrics.contains(.reps) {
                    repsChoice
                }
                if item.mode == .simple {
                    simpleFields
                } else {
                    setTable
                }
                if exercise?.unilateral == true && type.metrics.contains(.duration) {
                    sidesPause
                }
                note
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
        .sheet(isPresented: $replacing) {
            ExerciseReplacer(kept: keptText) { exercise in
                item.replaceExercise(with: exercise.id)
            }
        }
        .alert(
            Text(verbatim: asking.map(questionTitle) ?? ""),
            isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } },
            presenting: asking
        ) { question in
            Button("Yes, the next sets") {
                toFollowing[Self.followingKey(question.field)] = true
                item.targets = PlannedSetEdits.settingFollowing(item.targets, question.field, to: question.value, after: question.set)
            }
            Button("No, this set only", role: .cancel) {
                toFollowing[Self.followingKey(question.field)] = false
            }
        } message: { question in
            Text(verbatim: questionMessage(question))
        }
    }

    // Its name, whether it is done one side at a time, its number of sets.
    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name)
                .font(.headline)
                .lineLimit(collapsed ? 1 : nil)
            if !collapsed, exercise?.unilateral == true {
                Tag(Text("One side at a time"), color: Color(.oneSide))
            }
            Text("\(item.targets.count) sets")
                .font(.subheadline)
                .foregroundStyle(Color(.secondaryText))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // An exercise not on this device, while the exercises are not put in order.
    @ViewBuilder
    private var replaceButton: some View {
        if exercise == nil && !collapsed {
            // The text in the color made to be read on the accent color, in light and dark appearance.
            Button {
                replacing = true
            } label: {
                Text("Replace")
                    .foregroundStyle(.onTint)
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .frame(minHeight: 44)
        }
    }

    // "The sets (1 × 10 · rest 0:00) are kept."
    private var keptText: Text {
        let sets = PlannedSets(item.targets, type: type, equipment: [], unit: units.weight)
        let text = SetsText(units: units).working(sets, type: type, perSide: false, sidesPauseS: nil)
        return Text("The sets (\(text)) are kept.")
    }

    // Hidden while the exercises are put in order. Asked first, where the button is.
    @ViewBuilder
    private var removeButton: some View {
        if !collapsed {
            Button {
                confirmingRemove = true
            } label: {
                Label("Remove \(name)", systemImage: "trash")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(Color(.secondaryText))
            .confirmationDialog("Delete “\(name)” from this workout?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                Button("Delete this exercise", role: .destructive, action: remove)
            }
        }
    }

    // MARK: Reps

    private var isRange: Bool {
        type.metrics.contains(.reps) && (rangeChosen ?? PlannedSetEdits.hasRange(item.targets))
    }

    // One number of reps, or a range: from the least to the most.
    @ViewBuilder
    private var repsChoice: some View {
        // Read by the picker.
        let title = Text("Repetitions")
            .accessibilityHidden(true)
        let picker = Picker("Repetitions", selection: Binding { isRange } set: { chooseRange($0) }) {
            Text("Fixed")
                .tag(false)
            Text("Range")
                .tag(true)
        }
        .pickerStyle(.segmented)
        if stacked {
            VStack(alignment: .leading, spacing: 6) {
                title
                picker
            }
        } else {
            HStack(spacing: 12) {
                title
                    .frame(maxWidth: .infinity, alignment: .leading)
                picker
                    .frame(width: 204)
            }
        }
    }

    // Fixed keeps the least of each range. A range starts without the most, to be typed, or with the one it had.
    private func chooseRange(_ range: Bool) {
        focus.wrappedValue = nil
        rangeChosen = range
        var targets = item.targets
        for (index, id) in item.setIDs.enumerated() where targets.indices.contains(index) {
            if range {
                let most = droppedMaxReps[id]
                targets[index].maxReps = most.flatMap { $0 > (targets[index].reps ?? 0) ? $0 : nil }
            } else {
                droppedMaxReps[id] = targets[index].maxReps
                targets[index].maxReps = nil
            }
        }
        item.targets = targets
    }

    // The two boxes of a range, a dash between them; `titled`: under the title of the column, over the dash.
    @ViewBuilder
    private func rangeBoxes<Box: View>(titled: Bool, @ViewBuilder box: (SetField) -> Box) -> some View {
        if stacked {
            labeled(label(.reps)) {
                HStack(spacing: 8) {
                    box(.reps)
                    dash
                    box(.maxReps)
                }
            }
        } else {
            box(.reps)
                .frame(maxWidth: .infinity)
            if titled {
                VStack(spacing: 4) {
                    rangeTitle
                        .font(.caption)
                        .foregroundStyle(Color(.secondaryText))
                    dash
                }
            } else {
                dash
            }
            box(.maxReps)
                .frame(maxWidth: .infinity)
        }
    }

    private static var dashWidth: CGFloat {
        8
    }

    private var dash: some View {
        Text(verbatim: "–")
            .font(.body.weight(.semibold))
            .foregroundStyle(Color(.secondaryText))
            .fixedSize()
            .frame(width: Self.dashWidth)
            .frame(minHeight: max(44, boxHeight))
            .accessibilityHidden(true)
    }

    // Wider than the dash it is centered on: over the two boxes.
    private var rangeTitle: some View {
        label(.reps)
            .lineLimit(1)
            .fixedSize()
            .frame(width: Self.dashWidth)
    }

    // A box of a range left: the range put right. The range stays chosen while the most is being typed again.
    private func settleRange(_ field: SetField, on set: Int?) {
        guard isRange else { return }
        rangeChosen = true
        item.targets = PlannedSetEdits.settlingRange(item.targets, shown: shownTargets, after: field, at: set)
    }

    // The sets with the values left to work out.
    private var shownTargets: [SetTarget] {
        Warmups.filledIn(item.targets, type: type, equipment: exercise?.equipment ?? [], unit: fields.weightUnit)
    }

    // MARK: Simple mode

    // One value for all the sets: their number, the measures of the type, the rest.
    private var simpleFields: some View {
        let first = item.targets.first { $0.kind != .warmup } ?? item.targets.first
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
        return layout {
            labeled(Text("Sets")) {
                ValueField(
                    Text("Number of sets"),
                    value: Double(item.targets.count),
                    format: { $0.map { Int($0).formatted() } ?? "" },
                    parse: { FieldText.count($0).flatMap { (1...30).contains($0) ? Double($0) : nil } },
                    focus: focus,
                    field: .setCount(item.id)
                ) { count in
                    item.targets = PlannedSetEdits.withCount(item.targets, Int(count ?? 1))
                }
            }
            ForEach(columns, id: \.self) { field in
                if field == .reps && isRange {
                    rangeBoxes(titled: true) { bound in
                        simpleBox(bound, first: first)
                    }
                } else {
                    labeled(label(field)) {
                        simpleBox(field, first: first)
                    }
                }
            }
        }
    }

    private func simpleBox(_ field: SetField, first: SetTarget?) -> some View {
        box(field, label: spoken(field), value: first?[field], editing: .value(item.id, set: nil, field)) { value in
            item.targets = PlannedSetEdits.settingAll(item.targets, field, to: value)
        }
    }

    // MARK: Set by set

    // A row for each set: warm-up or number, its values, its rest.
    private var setTable: some View {
        let shown = shownTargets
        return VStack(spacing: 6) {
            if !stacked {
                HStack(spacing: 6) {
                    Text("Set")
                        .frame(width: 44)
                    ForEach(columns, id: \.self) { field in
                        if field == .reps && isRange {
                            Color.clear
                                .frame(height: 0)
                                .frame(maxWidth: .infinity)
                            rangeTitle
                            Color.clear
                                .frame(height: 0)
                                .frame(maxWidth: .infinity)
                        } else {
                            label(field)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(Color(.secondaryText))
            }
            ForEach(item.setIDs, id: \.self) { id in
                let index = item.setIDs.firstIndex(of: id) ?? 0
                SwipeToDelete(enabled: true, isOpen: Binding { openSet == id } set: { openSet = $0 ? id : nil }) {
                    removeSet(id)
                } content: {
                    setRow(index, id: id, shown: shown)
                }
                // Asked where the set was.
                .confirmationDialog(
                    "Delete “\(name)” from this workout?",
                    isPresented: Binding { confirmingLastSet == id } set: { if !$0 { confirmingLastSet = nil } },
                    titleVisibility: .visible
                ) {
                    Button("Delete this exercise", role: .destructive, action: remove)
                } message: {
                    Text("This is its last set: the exercise is deleted with it.")
                }
            }
            Button {
                item.targets = PlannedSetEdits.addingSet(item.targets, shown: shown, type: type, unit: fields.weightUnit)
            } label: {
                Label("Add a set", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func setRow(_ index: Int, id: UUID, shown: [SetTarget]) -> some View {
        let kind = kindButton(index, id: id, shown: shown)
        let boxes = ForEach(columns, id: \.self) { field in
            if field == .reps && isRange {
                rangeBoxes(titled: false) { bound in
                    setBox(bound, on: index, shown: shown[index])
                }
            } else if stacked {
                labeled(label(field)) {
                    setBox(field, on: index, shown: shown[index])
                }
            } else {
                setBox(field, on: index, shown: shown[index])
                    .frame(maxWidth: .infinity)
            }
        }
        if stacked {
            VStack(alignment: .leading, spacing: 6) {
                kind
                boxes
            }
            .padding(.vertical, 6)
        } else {
            HStack(spacing: 6) {
                kind
                    .frame(width: 44)
                boxes
            }
        }
    }

    // `shown`: the set with the values left to work out.
    private func setBox(_ field: SetField, on index: Int, shown: SetTarget) -> some View {
        let target = item.targets[index]
        let number = index + 1
        // The most reps of a warm-up follow the first working set, unless typed in.
        let workedOut = field == .maxReps
            ? target.maxReps == nil && shown.maxReps != nil
            : PlannedSetEdits.isWorkedOut(target, field, type: type)
        return box(
            field,
            label: String(localized: "Set \(number), \(spoken(field))"),
            value: shown[field],
            workedOut: workedOut,
            canWorkOut: PlannedSetEdits.canWorkOut(target, field, type: type),
            set: index,
            editing: .value(item.id, set: index, field)
        ) { value in
            item.targets = PlannedSetEdits.setting(item.targets, field, to: value, at: index)
        }
    }

    // "W" for a warm-up, the number of a working set: a tap switches between the two.
    private func kindButton(_ index: Int, id: UUID, shown: [SetTarget]) -> some View {
        let warmup = item.targets[index].kind == .warmup
        let working = item.targets[...index].count(where: { $0.kind != .warmup })
        return Button {
            item.targets = PlannedSetEdits.switchingKind(item.targets, shown: shown, at: index, type: type)
        } label: {
            Group {
                if warmup {
                    Text("W")
                } else {
                    Text(verbatim: working.formatted())
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(warmup ? Color(.warmup) : .primary)
            .frame(maxWidth: stacked ? 88 : .infinity, minHeight: 44)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Set \(index + 1)"))
        .accessibilityValue(warmup ? Text("Warm-up") : Text("Working set \(working)"))
        .accessibilityHint(Text("Switches between warm-up and working set."))
        .accessibilityActions {
            Button("Delete set") {
                removeSet(id)
            }
        }
    }

    // The only set goes with the exercise, once confirmed.
    private func removeSet(_ id: UUID) {
        if item.targets.count > 1 {
            item.removeSet(id)
        } else {
            confirmingLastSet = id
        }
    }

    // MARK: Sides, note

    // A timed exercise done one side then the other: whether to pause to change sides here, and how long.
    private var sidesPause: some View {
        let pauses = item.bySide != false
        return VStack(spacing: 8) {
            Toggle("Pause to change sides", isOn: Binding { pauses } set: { item.bySide = $0 ? nil : false })
            HStack {
                Text("Pause duration")
                Spacer()
                DurationField(
                    label: Text("Pause duration"),
                    value: Double(item.switchS ?? defaultSwitchSidesS),
                    title: String(localized: "Pause duration"),
                    subtitle: name,
                    format: { fields.text($0, of: .rest) },
                    focus: focus
                ) { seconds in
                    item.switchS = seconds.map { Int($0) }
                }
                .frame(width: stacked ? 160 : 96)
            }
            .disabled(!pauses)
            .opacity(pauses ? 1 : 0.5)
        }
    }

    private var note: some View {
        HStack(spacing: 8) {
            Image(systemName: "pencil")
                .foregroundStyle(Color(.secondaryText))
                .accessibilityHidden(true)
            TextField(text: $item.note, prompt: Text("Add a note (machine setting, cue…)").foregroundStyle(Color(.secondaryText)), axis: .vertical) {
                Text("Note for \(name)")
            }
            .focused(focus, equals: .note(item.id))
            .id(EditorField.note(item.id))
            .font(.subheadline)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
    }

    // MARK: Boxes

    // The measures of the type, then the rest.
    private var columns: [SetField] {
        type.metrics.map(SetField.init) + [.rest]
    }

    // A rest opens wheels, the other values the keyboard (a time typed like a timer keypad). `set`: the one the box is
    // for, none in simple mode. The most reps of a range can be left out: its box says "max" on a working set.
    @ViewBuilder
    private func box(
        _ field: SetField,
        label: String,
        value: Double?,
        workedOut: Bool = false,
        canWorkOut: Bool = false,
        set: Int? = nil,
        editing: EditorField,
        commit: @escaping (Double?) -> Void
    ) -> some View {
        if field == .rest {
            DurationField(
                label: Text(verbatim: label),
                value: value,
                title: String(localized: "Rest"),
                subtitle: wheelsSubtitle(set),
                format: { fields.text($0, of: field) },
                focus: focus,
                commit: commit
            )
        } else {
            ValueField(
                Text(verbatim: label),
                value: value,
                format: { fields.boxText($0, of: field) },
                parse: { fields.value($0, of: field) },
                keyboard: field == .weight || field == .distance ? .decimalPad : .numberPad,
                isTime: field == .duration,
                workedOut: workedOut,
                canWorkOut: canWorkOut || field == .maxReps,
                prompt: field == .maxReps ? maxRepsPrompt(set) : "–",
                focus: focus,
                field: editing,
                end: { start in
                    if field == .reps || field == .maxReps {
                        settleRange(field, on: set)
                    }
                    if let set {
                        typed(field, on: set, from: start)
                    }
                }
            ) { value in
                if field == .maxReps {
                    rangeChosen = true
                }
                commit(value)
            }
        }
    }

    private func maxRepsPrompt(_ set: Int?) -> String {
        if let set, item.targets.indices.contains(set), item.targets[set].kind == .warmup {
            return ""
        }
        return String(localized: "max")
    }

    // MARK: Following sets

    // A value typed on a set, its box left: it goes to the following working sets that do not have it, as chosen
    // the first time it is asked for this value of the exercise; once for the two numbers of a range.
    private func typed(_ field: SetField, on set: Int, from start: Double?) {
        guard item.targets.indices.contains(set), let value = item.targets[set][field], value != start else { return }
        let sets = PlannedSetEdits.following(item.targets, field, after: set, differingFrom: value)
        guard !sets.isEmpty else { return }
        switch toFollowing[Self.followingKey(field)] {
        case true?:
            item.targets = PlannedSetEdits.settingFollowing(item.targets, field, to: value, after: set)
        case false?:
            break
        case nil:
            // The keyboard goes: a box of the following sets keeps no text typed before they change.
            focus.wrappedValue = nil
            asking = FollowingQuestion(field: field, value: value, set: set, sets: sets)
        }
    }

    private static func followingKey(_ field: SetField) -> SetField {
        field == .maxReps ? .reps : field
    }

    // "Put 16 kg on the next sets?"
    private func questionTitle(_ question: FollowingQuestion) -> String {
        String(localized: "Put \(valueText(question.value, of: question.field)) on the next sets?")
    }

    // "Sets 2 to 4 of Bench press.", by their numbers as working sets.
    private func questionMessage(_ question: FollowingQuestion) -> String {
        let numbers = question.sets.map { set in item.targets[...set].count(where: { $0.kind != .warmup }) }
        guard let first = numbers.first, let last = numbers.last else { return "" }
        return first == last ? String(localized: "Set \(first) of \(name).") : String(localized: "Sets \(first) to \(last) of \(name).")
    }

    // A value with its unit: "16 kg", "12 reps", "0:40", "5 km".
    private func valueText(_ value: Double, of field: SetField) -> String {
        switch field {
        case .weight:
            measured(Measurement(value: value / fields.weightUnit.grams, unit: fields.weightUnit == .kg ? UnitMass.kilograms : .pounds))
        case .distance:
            measured(Measurement(value: value / FieldText.metres(fields.distanceUnit), unit: fields.distanceUnit == .km ? UnitLength.kilometers : .miles))
        case .reps, .maxReps:
            String(localized: "\(Int(value.rounded())) reps")
        case .duration, .rest:
            fields.text(value, of: field)
        }
    }

    private func measured<Kind: Dimension>(_ measurement: Measurement<Kind>) -> String {
        measurement.formatted(
            .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...2)))
                .locale(fields.locale)
        )
    }

    // What the wheels of a duration are for: "Set 1 · Bench press", "Warm-up · Bench press", or the exercise alone.
    private func wheelsSubtitle(_ set: Int?) -> String {
        guard let set, item.targets.indices.contains(set) else { return name }
        let which = item.targets[set].kind == .warmup
            ? String(localized: "Warm-up")
            : String(localized: "Set \(item.targets[...set].count(where: { $0.kind != .warmup }))")
        return "\(which) · \(name)"
    }

    // A box under its label, or beside it with the largest text sizes.
    @ViewBuilder
    private func labeled<Box: View>(_ label: Text, @ViewBuilder box: () -> Box) -> some View {
        if stacked {
            HStack {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)
                box()
                    .frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: 4) {
                label
                    .font(.caption)
                    .foregroundStyle(Color(.secondaryText))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                box()
            }
            .frame(maxWidth: .infinity)
        }
    }

    // The title of a column: "kg", "Reps", "Time/side", "Rest"…
    private func label(_ field: SetField) -> Text {
        Text(verbatim: label(field, long: false))
    }

    // As VoiceOver reads a box: each of the two of a range says which it is.
    private func spoken(_ field: SetField) -> String {
        let title = label(field, long: true)
        guard isRange else { return title }
        return switch field {
        case .reps: String(localized: "\(title), minimum")
        case .maxReps: String(localized: "\(title), maximum")
        default: title
        }
    }

    // `long`: as VoiceOver reads it, the units in words.
    private func label(_ field: SetField, long: Bool) -> String {
        fields.columnTitle(field, type: type, perSide: perSide, long: long)
    }
}
