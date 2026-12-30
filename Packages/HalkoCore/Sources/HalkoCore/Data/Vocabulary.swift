import Foundation

// Values shared with the server (`shared/src/domain.ts`): the raw values are the ones of the sync rows.
// Units stored everywhere: grams, metres, seconds.

public enum Sport: String, Codable, Sendable, CaseIterable {
    case strength, running, cycling, cardio, other
}

public enum ExerciseSource: String, Codable, Sendable {
    case builtin, custom
}

// What a set of the exercise records.
public enum ExerciseType: String, Codable, Sendable, CaseIterable {
    case weightReps = "weight_reps"
    case bodyweightReps = "bw_reps"
    case weightedBodyweight = "weighted_bw"
    case assistedBodyweight = "assisted_bw"
    case duration
    case durationWeight = "duration_weight"
    case distanceDuration = "distance_duration"
    case weightDistance = "weight_distance"
}

public enum Metric: Sendable {
    case reps, weight, duration, distance
}

extension ExerciseType {
    public var metrics: [Metric] {
        switch self {
        case .weightReps, .weightedBodyweight, .assistedBodyweight: [.weight, .reps]
        case .bodyweightReps: [.reps]
        case .duration: [.duration]
        case .durationWeight: [.weight, .duration]
        case .distanceDuration: [.duration, .distance]
        case .weightDistance: [.weight, .distance]
        }
    }
}

// Seconds to change sides, for a workout item that does not set it.
public let defaultSwitchSidesS = 5

// Same granularity as free-exercise-db.
public enum Muscle: String, Codable, Sendable, CaseIterable {
    case abs, abductors, adductors, biceps, calves, chest, forearms, glutes, hamstrings, lats
    case lowerback, middleback, neck, quads, shoulders, traps, triceps
}

public enum SetKind: String, Codable, Sendable, CaseIterable {
    case warmup, normal, drop, failure
}

// `simple` repeats identical targets; `perSet` gives each set its own.
public enum ItemMode: String, Codable, Sendable {
    case simple
    case perSet = "per_set"
}

// One planned set of a workout item.
public struct SetTarget: Codable, Hashable, Sendable {
    public var kind: SetKind
    public var reps: Int?
    // The most reps, when they are planned as a range (8 to 10) of which `reps` is the least; nil: `reps` exactly.
    public var maxReps: Int?
    public var weightG: Int?
    public var durationS: Double?
    public var distanceM: Double?
    public var restS: Int?

    public init(
        kind: SetKind,
        reps: Int? = nil,
        maxReps: Int? = nil,
        weightG: Int? = nil,
        durationS: Double? = nil,
        distanceM: Double? = nil,
        restS: Int? = nil
    ) {
        self.kind = kind
        self.reps = reps
        self.maxReps = maxReps
        self.weightG = weightG
        self.durationS = durationS
        self.distanceM = distanceM
        self.restS = restS
    }

    // The reps to aim for, when they are a range.
    public var repRange: ClosedRange<Int>? {
        guard let reps, let maxReps, maxReps > reps else { return nil }
        return reps...maxReps
    }
}

// Name and instructions of a library exercise in one language.
public struct ExerciseText: Codable, Hashable, Sendable {
    public var name: String
    public var instructions: [String]
}
