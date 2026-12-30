import Foundation

// Changes to the planned sets of an exercise of a workout being edited, as the editor of the website makes them
// (`client/src/lib/targets.ts`).

// A value of a planned set: a measure of its type, the most reps of a range, or the rest after it.
public enum SetField: Hashable, Sendable {
    case reps, maxReps, weight, duration, distance, rest

    public init(_ metric: Metric) {
        self = switch metric {
        case .reps: .reps
        case .weight: .weight
        case .duration: .duration
        case .distance: .distance
        }
    }
}

extension SetTarget {
    // In stored units: reps, grams, seconds, metres, seconds of rest.
    public subscript(field: SetField) -> Double? {
        get {
            switch field {
            case .reps: reps.map(Double.init)
            case .maxReps: maxReps.map(Double.init)
            case .weight: weightG.map(Double.init)
            case .duration: durationS
            case .distance: distanceM
            case .rest: restS.map(Double.init)
            }
        }
        set {
            switch field {
            case .reps: reps = newValue.map { Int($0.rounded()) }
            case .maxReps: maxReps = newValue.map { Int($0.rounded()) }
            case .weight: weightG = newValue.map { Int($0.rounded()) }
            case .duration: durationS = newValue
            case .distance: distanceM = newValue
            case .rest: restS = newValue.map { Int($0.rounded()) }
            }
        }
    }
}

public enum PlannedSetEdits {
    // What a newly added exercise plans without anything known of it: per type, as the website.
    public static func defaultTargets(_ type: ExerciseType, unit: WeightUnit) -> [SetTarget] {
        let (sets, target): (Int, SetTarget) = switch type {
        case .weightReps: (3, SetTarget(kind: .normal, reps: 10, weightG: 20_000, restS: 90))
        case .bodyweightReps: (3, SetTarget(kind: .normal, reps: 10, restS: 90))
        case .weightedBodyweight: (3, SetTarget(kind: .normal, reps: 8, weightG: 5000, restS: 90))
        case .assistedBodyweight: (3, SetTarget(kind: .normal, reps: 8, weightG: 20_000, restS: 90))
        case .duration: (3, SetTarget(kind: .normal, durationS: 30, restS: 60))
        case .durationWeight: (3, SetTarget(kind: .normal, weightG: 10_000, durationS: 30, restS: 60))
        case .distanceDuration: (1, SetTarget(kind: .normal, durationS: 1200, distanceM: 5000, restS: 0))
        case .weightDistance: (3, SetTarget(kind: .normal, weightG: 24_000, distanceM: 40, restS: 90))
        }
        var nice = target
        nice.weightG = target.weightG.map(unit.nice)
        return Array(repeating: nice, count: sets)
    }

    // Simple mode is N identical working sets: leaving set by set keeps the first working set as the model.
    public static func simple(_ targets: [SetTarget]) -> [SetTarget] {
        let working = targets.filter { $0.kind != .warmup }
        guard var model = working.first ?? targets.first else { return [] }
        model.kind = .normal
        return Array(repeating: model, count: max(1, working.count))
    }

    // Simple mode: `count` sets like the first.
    public static func withCount(_ targets: [SetTarget], _ count: Int) -> [SetTarget] {
        guard let model = targets.first, count >= 1 else { return targets }
        return Array(repeating: model, count: count)
    }

    // Simple mode: a value typed applies to every set.
    public static func settingAll(_ targets: [SetTarget], _ field: SetField, to value: Double?) -> [SetTarget] {
        targets.map { target in
            var changed = target
            changed[field] = value
            return changed
        }
    }

    // A value typed on set `index`: it stays on that set, until asked to go to the following ones.
    public static func setting(_ targets: [SetTarget], _ field: SetField, to value: Double?, at index: Int) -> [SetTarget] {
        guard targets.indices.contains(index) else { return targets }
        var changed = targets
        changed[index][field] = value
        return changed
    }

    // The working sets after working set `index` whose value is not `value`: those it can go to, up or down. None
    // for a warm-up, worked out from the working sets, nor for the rest, each set's own; the most reps of a range do
    // not go to a set that starts from as many or more.
    public static func following(_ targets: [SetTarget], _ field: SetField, after index: Int, differingFrom value: Double) -> [Int] {
        guard field != .rest, targets.indices.contains(index), targets[index].kind != .warmup else { return [] }
        return targets.indices.filter { set in
            guard set > index, targets[set].kind != .warmup, targets[set][field] != value else { return false }
            return field != .maxReps || value > Double(targets[set].reps ?? 0)
        }
    }

    // `value` on those working sets after set `index`.
    public static func settingFollowing(_ targets: [SetTarget], _ field: SetField, to value: Double, after index: Int) -> [SetTarget] {
        var changed = targets
        for set in following(targets, field, after: index, differingFrom: value) {
            changed[set][field] = value
            // The most reps are left to type again once the least reach them.
            if let reps = changed[set].reps, let maxReps = changed[set].maxReps, maxReps <= reps {
                changed[set].maxReps = nil
            }
        }
        return changed
    }

    // Whether some set plans a range of reps.
    public static func hasRange(_ targets: [SetTarget]) -> Bool {
        targets.contains { $0.maxReps != nil }
    }

    // The ranges put right once the box of the least reps (`field` .reps) or of the most (.maxReps) is left, on set
    // `index` or on every set (nil). The least reaching the most: the most is left to type again. The most below the
    // least: the two change places. The same number twice: that number alone. `shown`: the sets as shown.
    public static func settlingRange(_ targets: [SetTarget], shown: [SetTarget], after field: SetField, at index: Int?) -> [SetTarget] {
        var changed = targets
        for set in targets.indices where index == nil || set == index {
            guard shown.indices.contains(set), let least = shown[set].reps, let most = targets[set].maxReps, most <= least else { continue }
            if field == .maxReps && most < least {
                changed[set].reps = most
                changed[set].maxReps = least
            } else {
                changed[set].maxReps = nil
            }
        }
        return changed
    }

    // As it is saved, even from a box still typed in: a range from the least to the most, and one number alone in `reps`.
    static func settled(_ target: SetTarget) -> SetTarget {
        guard let most = target.maxReps else { return target }
        var settled = target
        if let least = target.reps {
            settled.reps = min(least, most)
            settled.maxReps = least == most ? nil : max(least, most)
        } else if target.kind != .warmup {
            settled.reps = most
            settled.maxReps = nil
        }
        return settled
    }

    // A set like the last one shown (its warm-up values filled in), as a working set.
    public static func addingSet(_ targets: [SetTarget], shown: [SetTarget], type: ExerciseType, unit: WeightUnit) -> [SetTarget] {
        guard var last = shown.last else { return Array(defaultTargets(type, unit: unit).prefix(1)) }
        last.kind = .normal
        return targets + [last]
    }

    // Set `index` turned into a warm-up, its values left to work out from the working sets, or into a working set
    // with the values it showed. `shown`: the sets as shown (`Warmups.filledIn`).
    public static func switchingKind(_ targets: [SetTarget], shown: [SetTarget], at index: Int, type: ExerciseType) -> [SetTarget] {
        guard targets.indices.contains(index) else { return targets }
        var changed = targets
        if targets[index].kind == .warmup {
            changed[index] = shown[index]
            changed[index].kind = .normal
        } else {
            changed[index].kind = .warmup
            if Warmups.weighted.contains(type) {
                changed[index].weightG = nil
                if type == .weightReps {
                    changed[index].reps = nil
                    changed[index].maxReps = nil
                }
            }
        }
        return changed
    }

    // Whether a warm-up value is worked out from the working sets, not typed in.
    public static func isWorkedOut(_ target: SetTarget, _ field: SetField, type: ExerciseType) -> Bool {
        target.kind == .warmup && target[field] == nil && Warmups.weighted.contains(type)
            && (field == .weight || (field == .reps && type == .weightReps))
    }

    // Whether emptying the value of a warm-up gives it back to the working sets to work out.
    public static func canWorkOut(_ target: SetTarget, _ field: SetField, type: ExerciseType) -> Bool {
        var empty = target
        empty[field] = nil
        return isWorkedOut(empty, field, type: type)
    }
}
