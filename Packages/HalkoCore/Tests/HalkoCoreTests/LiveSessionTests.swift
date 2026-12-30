import Foundation
import SwiftData
import Testing
@testable import HalkoCore

struct LiveSessionTests {
    let container: ModelContainer
    let context: ModelContext
    let workout: Workout
    let items: [WorkoutItem]
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        container = try HalkoStore.container(inMemory: true)
        context = ModelContext(container)
        let workout = Workout(name: "Push A", position: 0)
        self.workout = workout
        context.insert(workout)
        context.insert(Exercise(id: "bench", name: "Bench press", exerciseType: .weightReps, equipment: ["barbell"]))
        context.insert(Exercise(id: "curl", name: "Curl", exerciseType: .weightReps, unilateral: true))
        let set = SetTarget(kind: .normal, reps: 8, weightG: 80_000, restS: 150)
        let curl = SetTarget(kind: .normal, reps: 10, weightG: 12_000, restS: 60)
        items = [
            WorkoutItem(workoutID: workout.id, exerciseID: "bench", position: 0, targets: [set, set]),
            WorkoutItem(workoutID: workout.id, exerciseID: "curl", position: 1, targets: [curl]),
        ]
        for item in items {
            context.insert(item)
        }
        try context.save()
    }

    func session(_ state: LiveState) throws -> Session {
        let id = state.sessionID
        return try #require(try context.fetch(FetchDescriptor(predicate: #Predicate<Session> { $0.id == id })).first)
    }

    @Test("Starting makes the session row and takes the plan of the workout")
    func starting() throws {
        let state = try context.startSession(of: workout, now: start)
        let session = try session(state)
        #expect(session.name == "Push A")
        #expect(session.workoutID == workout.id)
        #expect(session.endedAt == nil)
        #expect(state.plan.map(\.exerciseID) == ["bench", "curl"])
        #expect(state.plan[1].unilateral)
        #expect(state.livePlan.steps.count == 3)
    }

    @Test("A set validated is recorded, then the next one comes after the rest")
    func validating() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 10, weightG: 80_000), now: start + 60)
        let sets = try context.sets(of: state.sessionID)
        #expect(sets.count == 1)
        #expect(sets[0].reps == 10)
        #expect(sets[0].workoutItemID == items[0].id)
        #expect(state.cursor == 1)
        #expect(state.restEndsAt == start + 60 + 150)
        #expect(state.isResting(at: start + 100))
        // The next set of the exercise keeps its own values.
        #expect(state.edits.isEmpty)

        // Corrected: no new rest.
        state.endRest()
        try context.logSet(&state, step: 0, values: SetValues(reps: 9, weightG: 80_000), now: start + 120)
        #expect(try context.sets(of: state.sessionID).map(\.reps) == [9])
        #expect(state.restEndsAt == nil)
    }

    @Test("A set done one side at a time is marked so; the last set has no rest")
    func lastSet() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 8, weightG: 80_000), now: start + 60)
        try context.logSet(&state, step: 1, values: SetValues(reps: 8, weightG: 80_000), now: start + 300)
        try context.logSet(&state, step: 2, values: SetValues(reps: 10, weightG: 12_000), now: start + 600)
        #expect(try context.sets(of: state.sessionID).last?.unilateral == true)
        #expect(state.restEndsAt == nil)
        #expect(state.cursor == 2)
    }

    @Test("A set chosen out of order is the one to do; the sets after it come next, those skipped later")
    func goingTo() throws {
        var state = try context.startSession(of: workout, now: start)
        state.goTo(step: 2)
        #expect(state.cursor == 2)
        try context.logSet(&state, step: 2, values: SetValues(reps: 10, weightG: 12_000), now: start + 60)
        // Nothing after it: back to the first set skipped.
        #expect(state.cursor == 0)
        state.goTo(step: 7)
        #expect(state.cursor == 0)
    }

    @Test("Undoing a set makes it the one to do again")
    func undoing() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 10, weightG: 80_000), now: start + 60)
        try context.unlogSet(&state, item: 0, set: 0, now: start + 70)
        #expect(try context.sets(of: state.sessionID).isEmpty)
        #expect(state.cursor == 0)
    }

    @Test("A set added repeats the last one, for the session only")
    func addingASet() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.addSet(&state, item: 1, unit: .kg)
        #expect(state.livePlan.setCount(1) == 2)
        #expect(state.plan[1].targets[1] == state.plan[1].targets[0])
        #expect(items[1].targets.count == 1)
    }

    @Test("A set deleted takes its record with it; the sets after it move up")
    func deletingASet() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 8, weightG: 80_000), now: start + 60)
        try context.logSet(&state, step: 1, values: SetValues(reps: 6, weightG: 80_000), now: start + 300)
        try context.deleteSet(&state, item: 0, set: 0, now: start + 400)
        let sets = try context.sets(of: state.sessionID)
        #expect(sets.map(\.setIndex) == [0])
        #expect(sets.map(\.reps) == [6])
        #expect(state.livePlan.setCount(0) == 1)
        // The curl is the set to do.
        #expect(state.cursor == 1)
    }

    @Test("An exercise deleted takes its sets with it; one keeps a set, the session an exercise")
    func deletingAnExercise() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 8, weightG: 80_000), now: start + 60)
        try context.deleteExercise(&state, item: 0, now: start + 100)
        #expect(state.plan.map(\.exerciseID) == ["curl"])
        #expect(try context.sets(of: state.sessionID).isEmpty)
        #expect(state.cursor == 0)
        #expect(!state.canDeleteExercise)
        #expect(!state.canDeleteSet(of: 0))
    }

    @Test("Values changed on a set to do are kept in the state until it is validated, and come back when it is undone")
    func changedValues() throws {
        var state = try context.startSession(of: workout, now: start)
        let first = LivePlan.key(items[0].id, 0)
        let second = LivePlan.key(items[0].id, 1)
        state.edits[first] = SetValues(reps: 6, weightG: 85_000)
        state.edits[second] = SetValues(reps: 5, weightG: 90_000)
        try context.logSet(&state, step: 0, values: SetValues(reps: 6, weightG: 85_000), now: start + 60)
        #expect(state.edits == [second: SetValues(reps: 5, weightG: 90_000)])

        try context.unlogSet(&state, item: 0, set: 0, now: start + 70)
        #expect(state.edits[first] == SetValues(reps: 6, weightG: 85_000))

        try context.deleteSet(&state, item: 0, set: 0, now: start + 80)
        #expect(state.edits == [first: SetValues(reps: 5, weightG: 90_000)])

        state.edits[LivePlan.key(items[1].id, 0)] = SetValues(reps: 12, weightG: 12_000)
        try context.deleteExercise(&state, item: 1, now: start + 90)
        #expect(state.edits == [first: SetValues(reps: 5, weightG: 90_000)])
    }

    @Test("A state kept before the values changed were in it still reads, without any")
    func olderState() throws {
        var state = try context.startSession(of: workout, now: start)
        state.edits[LivePlan.key(items[0].id, 0)] = SetValues(reps: 6)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        #expect(json["typed"] != nil)
        json["typed"] = nil
        let older = try JSONDecoder().decode(LiveState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(older.edits.isEmpty)
        state.edits = [:]
        #expect(try JSONDecoder().decode(LiveState.self, from: JSONEncoder().encode(state)) == state)
    }

    @Test("Finishing ends the session and gives the workouts the values done")
    func finishing() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 8, weightG: 85_000), now: start + 60)
        try context.logSet(&state, step: 1, values: SetValues(reps: 8, weightG: 85_000), now: start + 300)
        let session = try #require(try context.finishSession(state, now: start + 900))
        #expect(session.endedAt == start + 900)
        #expect(items[0].targets.allSatisfy { $0.weightG == 85_000 })
        #expect(items[0].mode == .simple)
        // Not done: unchanged.
        #expect(items[1].targets[0].weightG == 12_000)
    }

    @Test("Finishing keeps the range of reps planned, whatever the reps done, and takes the weight")
    func finishingRange() throws {
        let ranged = SetTarget(kind: .normal, reps: 8, maxReps: 10, weightG: 80_000, restS: 150)
        items[0].targets = [ranged, ranged]
        try context.save()
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 10, weightG: 82_500), now: start + 60)
        try context.logSet(&state, step: 1, values: SetValues(reps: 9, weightG: 82_500), now: start + 300)
        _ = try context.finishSession(state, now: start + 900)
        #expect(items[0].mode == .simple)
        #expect(items[0].targets.map(\.repRange) == [8...10, 8...10])
        #expect(items[0].targets.map(\.weightG) == [82_500, 82_500])
    }

    @Test("Finishing without a set done removes the session")
    func finishingEmpty() throws {
        let state = try context.startSession(of: workout, now: start)
        #expect(try context.finishSession(state, now: start + 60) == nil)
        #expect(try session(state).removed)
    }

    @Test("Last time: the sets of the last finished session, not those of the session in progress")
    func previous() throws {
        var first = try context.startSession(of: workout, now: start)
        try context.logSet(&first, step: 0, values: SetValues(reps: 6, weightG: 90_000), now: start + 60)
        _ = try context.finishSession(first, now: start + 900)
        var second = try context.startSession(of: workout, now: start + 86_400)
        try context.logSet(&second, step: 0, values: SetValues(reps: 8, weightG: 85_000), now: start + 86_460)
        #expect(try context.previousPerformance(of: "bench", excluding: second.sessionID) == [0: SetValues(reps: 6, weightG: 90_000)])
    }

    @Test("Last time: a set left out last time is the one of the session before that had it")
    func previousSetLeftOut() throws {
        var first = try context.startSession(of: workout, now: start)
        try context.logSet(&first, step: 0, values: SetValues(reps: 8, weightG: 80_000), now: start + 60)
        try context.logSet(&first, step: 1, values: SetValues(reps: 7, weightG: 80_000), now: start + 240)
        _ = try context.finishSession(first, now: start + 900)
        var second = try context.startSession(of: workout, now: start + 86_400)
        try context.logSet(&second, step: 0, values: SetValues(reps: 8, weightG: 85_000), now: start + 86_460)
        _ = try context.finishSession(second, now: start + 87_000)
        let third = try context.startSession(of: workout, now: start + 172_800)
        #expect(try context.previousPerformance(of: "bench", excluding: third.sessionID) == [
            0: SetValues(reps: 8, weightG: 85_000),
            1: SetValues(reps: 7, weightG: 80_000),
        ])
    }

    @Test("A session started elsewhere resumes at the first set not done")
    func resuming() throws {
        var state = try context.startSession(of: workout, now: start)
        try context.logSet(&state, step: 0, values: SetValues(reps: 8, weightG: 80_000), now: start + 60)
        let resumed = try context.resumedState(of: try session(state))
        #expect(resumed.cursor == 1)
        #expect(resumed.plan == state.plan)
    }

    @Test("The summary counts the working sets, the load moved and the records beaten")
    func summary() throws {
        var first = try context.startSession(of: workout, now: start)
        try context.logSet(&first, step: 0, values: SetValues(reps: 5, weightG: 80_000), now: start + 60)
        _ = try context.finishSession(first, now: start + 900)
        var second = try context.startSession(of: workout, now: start + 86_400)
        try context.logSet(&second, step: 0, values: SetValues(reps: 5, weightG: 90_000), now: start + 86_460)
        try context.logSet(&second, step: 2, values: SetValues(reps: 10, weightG: 12_000), now: start + 86_700)
        let session = try #require(try context.finishSession(second, now: start + 86_400 + 1800))
        let summary = try context.summary(of: session)
        #expect(summary.duration == 1800)
        #expect(summary.setCount == 2)
        // 90 × 5 + 12 × 10 per side.
        #expect(summary.volumeG == 450_000 + 240_000)
        #expect(summary.records.map(\.measure) == [.maxWeight, .sessionVolume, .bestSetVolume])
        #expect(summary.records.first?.before == 80_000)
    }
}
