#if DEBUG
import Foundation
import HalkoCore
import SwiftData

// Sample workouts for the interface tests (launch argument `-demo`), in a database kept in memory: the device's
// own data is never touched. The exercises are the embedded library's.
enum DemoData {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    // With `-empty` too: nothing made yet, as on a new iPhone.
    static func container() throws -> ModelContainer {
        let container = try HalkoStore.container(inMemory: true)
        if ProcessInfo.processInfo.arguments.contains("-empty") {
            return container
        }
        let context = container.mainContext
        let day: TimeInterval = 24 * 60 * 60

        let program = Folder(name: "PPL program", position: 0)
        let mobility = Folder(name: "Mobility", position: 1)
        let push = Workout(folderID: program.id, name: "Push A", position: 0)
        let pull = Workout(folderID: program.id, name: "Pull A", position: 1)
        let legs = Workout(folderID: program.id, name: "Legs", position: 2)
        let fullBody = Workout(name: "Full body express", position: 0)
        let core = Workout(name: "Core 15 min", position: 1)
        let morning = Workout(folderID: mobility.id, name: "Morning mobility", position: 0)
        let hips = Workout(folderID: mobility.id, name: "Hips", position: 1)
        context.insert(program)
        context.insert(mobility)
        for workout in [
            push,
            pull,
            legs,
            morning,
            hips,
            fullBody,
            core,
        ] {
            context.insert(workout)
        }

        // Push A as on the mockups: warm-ups worked out, a superset, an exercise done one side at a time.
        let work = { (sets: Int, target: SetTarget) in Array(repeating: target, count: sets) }
        let pushPlan: [(sourceRef: String, mode: ItemMode, superset: String?, targets: [SetTarget])] = [
            ("Barbell_Bench_Press_-_Medium_Grip", .perSet, nil, Array(repeating: SetTarget(kind: .warmup, restS: 60), count: 4)
                + work(4, SetTarget(kind: .normal, reps: 8, weightG: 80_000, restS: 150))),
            ("Dumbbell_Shoulder_Press", .simple, nil, work(3, SetTarget(kind: .normal, reps: 10, weightG: 22_000, restS: 120))),
            ("Cable_Crossover", .simple, "push-superset", work(3, SetTarget(kind: .normal, reps: 12, weightG: 15_000))),
            ("Dips_-_Triceps_Version", .simple, "push-superset", work(3, SetTarget(kind: .normal, reps: 10, restS: 120))),
            ("Side_Bridge", .simple, nil, work(3, SetTarget(kind: .normal, durationS: 40, restS: 60))),
        ]
        let pushItems = pushPlan.enumerated().map { position, plan in
            WorkoutItem(
                workoutID: push.id,
                exerciseID: "lib-\(plan.sourceRef)",
                position: position,
                mode: plan.mode,
                supersetGroup: plan.superset,
                targets: plan.targets
            )
        }
        for item in pushItems {
            context.insert(item)
        }

        let plan: [(Workout, [String])] = [
            (pull, ["Pullups", "Bent_Over_Barbell_Row", "Seated_Cable_Rows", "Romanian_Deadlift", "Hanging_Leg_Raise"]),
            (legs, ["Barbell_Full_Squat", "Leg_Press", "Dumbbell_Lunges", "Romanian_Deadlift", "Standing_Calf_Raises", "Superman"]),
            (fullBody, ["Barbell_Full_Squat", "Barbell_Bench_Press_-_Medium_Grip", "Pullups", "Dumbbell_Lunges", "Barbell_Deadlift", "Plank"]),
            (core, ["Plank", "Crunches", "Side_Bridge", "Russian_Twist"]),
        ]
        for (workout, exercises) in plan {
            for (position, sourceRef) in exercises.enumerated() {
                context.insert(WorkoutItem(
                    workoutID: workout.id,
                    exerciseID: "lib-\(sourceRef)",
                    position: position,
                    targets: Array(repeating: SetTarget(kind: .normal, reps: 8, weightG: 60_000, restS: 120), count: 4)
                ))
            }
        }

        #if os(watchOS)
        // A workout short enough for the watch's tests to do all of it.
        let quick = Workout(name: "Quick", position: 2)
        context.insert(quick)
        context.insert(WorkoutItem(
            workoutID: quick.id,
            exerciseID: "lib-Plank",
            position: 0,
            targets: Array(repeating: SetTarget(kind: .normal, durationS: 30, restS: 30), count: 2)
        ))
        #endif

        // An exercise made by the user, beside the library's, planned in Hips.
        let homePushUps = Exercise(
            name: "Home weighted push-ups",
            exerciseType: .weightedBodyweight,
            equipment: ["body only"],
            primaryMuscles: [.chest],
            secondaryMuscles: [.shoulders, .triceps]
        )
        context.insert(homePushUps)
        context.insert(WorkoutItem(workoutID: hips.id, exerciseID: homePushUps.id, position: 0, targets: [SetTarget(kind: .normal, reps: 10, weightG: 5000, restS: 60)]))
        // An exercise this device does not have, in Morning mobility.
        context.insert(WorkoutItem(workoutID: morning.id, exerciseID: "missing", position: 0, targets: [SetTarget(kind: .normal, reps: 10, restS: 0)]))

        context.insert(Session(workoutID: fullBody.id, name: fullBody.name, startedAt: .now - 5 * day, endedAt: .now - 5 * day + 3000))
        // Push A done before, heavier on the bench press: its records, with the session in progress.
        let earlier = Session(workoutID: push.id, name: push.name, startedAt: .now - 4 * day, endedAt: .now - 4 * day + 3600)
        context.insert(earlier)
        typealias DoneSet = (kind: SetKind, reps: Int, weightG: Int)
        // Push A over the weeks before, for the history: lighter, so that the session above beats its record.
        for (daysAgo, weightG) in [(11.0, 82_500), (19, 82_500), (33, 80_000), (47, 77_500), (61, 75_000), (75, 72_500)] {
            let past = Session(workoutID: push.id, name: push.name, startedAt: .now - daysAgo * day, endedAt: .now - daysAgo * day + 3240)
            context.insert(past)
            for setIndex in 0..<2 {
                context.insert(SetLog(
                    sessionID: past.id,
                    exerciseID: pushItems[0].exerciseID,
                    workoutItemID: pushItems[0].id,
                    position: 0,
                    setIndex: setIndex,
                    reps: 3,
                    weightG: weightG,
                    completedAt: past.startedAt + Double(5 + 4 * setIndex) * 60
                ))
            }
        }
        let warmups: [DoneSet] = [(.warmup, 10, 20_000), (.warmup, 5, 32_500), (.warmup, 3, 50_000), (.warmup, 2, 67_500)]
        let benchSets: [DoneSet] = warmups + [(.normal, 3, 85_000), (.normal, 3, 85_000)]
        for (setIndex, set) in benchSets.enumerated() {
            context.insert(SetLog(
                sessionID: earlier.id,
                exerciseID: pushItems[0].exerciseID,
                workoutItemID: pushItems[0].id,
                position: 0,
                setIndex: setIndex,
                kind: set.kind,
                reps: set.reps,
                weightG: set.weightG,
                completedAt: earlier.startedAt + Double(5 + 4 * setIndex) * 60
            ))
        }
        context.insert(Session(workoutID: core.id, name: core.name, startedAt: .now - day, endedAt: .now - day + 900))
        // Push A in progress, as on the mockups: the warm-ups and the first working set of the bench press done.
        let session = Session(workoutID: push.id, name: push.name, startedAt: .now - 24 * 60 - 12)
        context.insert(session)
        let todaySets: [DoneSet] = warmups + [(.normal, 8, 80_000)]
        for (setIndex, set) in todaySets.enumerated() {
            context.insert(SetLog(
                sessionID: session.id,
                exerciseID: pushItems[0].exerciseID,
                workoutItemID: pushItems[0].id,
                position: 0,
                setIndex: setIndex,
                kind: set.kind,
                reps: set.reps,
                weightG: set.weightG,
                completedAt: .now - Double(20 - 3 * setIndex) * 60
            ))
        }
        try context.save()
        // The plates of the mockups, and the weight they make.
        UserDefaults.standard.set(try JSONEncoder().encode(PlateSettings(barG: 20_000, targetG: 100_000, plates: [
            Plate(weightG: 25_000, count: 2),
            Plate(weightG: 20_000, count: 2),
            Plate(weightG: 15_000, count: 2),
            Plate(weightG: 10_000, count: 4),
            Plate(weightG: 5_000, count: 4),
            Plate(weightG: 2_500, count: 2),
        ])), forKey: PlateSettings.storageKey)
        // No exercise left chosen, nor language, units, alert of a rest, saving in Health or theme, by a test tried again.
        UserDefaults.standard.removeObject(forKey: "oneRepMaxExercise")
        AppLanguage.system.save(to: .standard)
        for key in [Units.weightKey, Units.distanceKey, HealthSaving.key, Appearance.key, ThemeColor.key] + RestAlertSettings.keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
        return container
    }
}
#endif
