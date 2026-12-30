import Foundation
import SwiftData
import Testing
@testable import HalkoCore

// The database as it was before the ranges of reps: `SetTarget` had no `maxReps`.
enum StoreBeforeRanges: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Exercise.self, Folder.self, Workout.self, WorkoutItem.self, Session.self, SetLog.self]
    }

    struct SetTarget: Codable, Hashable, Sendable {
        var kind: SetKind
        var reps: Int?
        var weightG: Int?
        var durationS: Double?
        var distanceM: Double?
        var restS: Int?
    }

    @Model
    final class WorkoutItem {
        #Index<WorkoutItem>([\.workoutID])

        @Attribute(.unique) var id: String
        var createdAt: Date
        var updatedAt: Date
        var removed: Bool
        var workoutID: String
        var exerciseID: String
        var position: Int
        var mode: ItemMode
        var supersetGroup: String?
        var targets: [SetTarget]
        var bySide: Bool?
        var switchS: Int?
        var note: String?

        init(id: String, workoutID: String, targets: [SetTarget]) {
            self.id = id
            createdAt = .now
            updatedAt = .now
            removed = false
            self.workoutID = workoutID
            exerciseID = "bench"
            position = 0
            mode = .simple
            self.targets = targets
        }
    }
}

struct StoreTests {
    @Test("Opens a database made before the ranges of reps, its sets kept, and saves a range in it")
    func beforeRanges() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "halko.store")
        do {
            let container = try ModelContainer(
                for: Schema(versionedSchema: StoreBeforeRanges.self),
                configurations: ModelConfiguration(url: url)
            )
            let context = ModelContext(container)
            let warmup = StoreBeforeRanges.SetTarget(kind: .warmup, restS: 60)
            let set = StoreBeforeRanges.SetTarget(kind: .normal, reps: 8, weightG: 80_000, restS: 150)
            context.insert(StoreBeforeRanges.WorkoutItem(id: "i1", workoutID: "w1", targets: [warmup, set]))
            try context.save()
        }
        do {
            let context = try ModelContext(HalkoStore.container(at: url))
            let item = try #require(try context.fetch(FetchDescriptor<WorkoutItem>()).first)
            #expect(item.id == "i1")
            #expect(item.targets == [
                SetTarget(kind: .warmup, restS: 60),
                SetTarget(kind: .normal, reps: 8, weightG: 80_000, restS: 150),
            ])
            item.targets[1].maxReps = 10
            try context.save()
        }
        let context = try ModelContext(HalkoStore.container(at: url))
        #expect(try context.fetch(FetchDescriptor<WorkoutItem>()).first?.targets[1].repRange == 8...10)
    }
}
