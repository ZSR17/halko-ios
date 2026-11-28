import HalkoCore
import SwiftUI

// The exercises to add to a workout, chosen in the list of the Exercises tab: as many as wanted, added in the order
// they were chosen.
struct ExercisePicker: View {
    let add: ([Exercise]) -> Void
    @State private var chosen: [Exercise] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExerciseBrowser { entry in
                let isChosen = chosen.contains { $0.id == entry.id }
                Button {
                    if isChosen {
                        chosen.removeAll { $0.id == entry.id }
                    } else {
                        chosen.append(entry.exercise)
                    }
                } label: {
                    ExerciseListRow(entry: entry, chosen: isChosen)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
            // ✕ and Add stay while searching.
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .navigationTitle("Add exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                    .accessibilityLabel(Text("Cancel"))
                    // Gray, as every Cancel: leaving is not the action expected.
                    .tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        add(chosen)
                        dismiss()
                    } label: {
                        Text("Add \(chosen.count)")
                    }
                    .disabled(chosen.isEmpty)
                }
            }
        }
    }
}

// An exercise to put in place of another, in the workout being edited: the first one touched.
struct ExerciseReplacer: View {
    // What is kept of the exercise replaced.
    let kept: Text
    let replace: (Exercise) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ExerciseBrowser(note: kept) { entry in
                Button {
                    replace(entry.exercise)
                    dismiss()
                } label: {
                    ExerciseListRow(entry: entry, chosen: false)
                }
                .buttonStyle(.plain)
            }
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .navigationTitle("Replace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                    .accessibilityLabel(Text("Cancel"))
                    .tint(.primary)
                }
            }
        }
    }
}
