import XCTest

final class WorkoutEditorTests: XCTestCase {
    @MainActor
    func testEditWorkout() throws {
        // Kilograms, as the sample workouts.
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        // Nothing changed yet.
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        XCTAssertTrue(app.element(containing: "5 exercises · 1 superset").exists)
        try app.auditScreen()
        snap("Edit workout")

        // A warm-up made a working set, then a warm-up again: as it was.
        let firstSet = app.buttons["Set 1"]
        XCTAssertEqual(firstSet.value as? String, "Warm-up")
        firstSet.tap()
        XCTAssertEqual(firstSet.value as? String, "Working set 1")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        firstSet.tap()
        XCTAssertEqual(firstSet.value as? String, "Warm-up")
        XCTAssertFalse(app.buttons["Save"].isEnabled)

        // The help of the (i), closed by a tap elsewhere.
        app.buttons["How editing works"].tap()
        XCTAssertTrue(app.element(containing: "Swipe a set left to delete it.").waitForExistence(timeout: 5))
        snap("Edit workout › Help")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        XCTAssertTrue(app.element(containing: "Swipe a set left to delete it.").waitForNonExistence(timeout: 5))

        // The bench press and the shoulder press made a superset.
        app.buttons["Link as a superset with the next"].firstMatch.tap()
        XCTAssertTrue(app.element(containing: "5 exercises · 2 supersets").waitForExistence(timeout: 5))
        app.swipeUp()
        snap("Edit workout, scrolled")
        app.swipeUp()
        try app.auditScreen()
        snap("Edit workout, end")

        // Taken out, then saved: the page has one exercise fewer.
        let remove = app.buttons["Remove Side Bridge"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        let confirm = app.buttons["Delete this exercise"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snap("Edit workout › Delete an exercise")
        confirm.tap()
        XCTAssertTrue(app.element(containing: "4 exercises · 2 supersets").waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Push A"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "4 exercises").waitForExistence(timeout: 5))
        XCTAssertFalse(app.element(containing: "Side Bridge").exists)
    }

    @MainActor
    func testDurationWheels() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        // Wheels instead of the keyboard.
        let rest = app.buttons["Set 1, Rest"]
        XCTAssertTrue(rest.waitForExistence(timeout: 5))
        let before = rest.value as? String
        rest.tap()
        let validate = app.buttons["Validate"]
        XCTAssertTrue(validate.waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Warm-up · Barbell Bench Press - Medium Grip").exists)
        XCTAssertEqual(app.pickerWheels.count, 2)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        try app.auditScreen()
        snap("Edit workout › Rest")

        // The seconds turned: the box shows them at once, kept once validated.
        app.pickerWheels.element(boundBy: 1).swipeUp()
        validate.tap()
        XCTAssertTrue(validate.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(rest.value as? String, before)
        XCTAssertTrue(app.buttons["Save"].isEnabled)
    }

    @MainActor
    func testFollowingSets() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        // The 4 working sets of the bench press, after its 4 warm-ups: 80 kg × 8.
        let weight = { (set: Int) in app.textFields["Set \(set), kilograms"] }
        let reps = { (set: Int) in app.textFields["Set \(set), Reps"] }

        // A weight typed on the first one, its box left: asked for the next ones.
        weight(5).tap()
        weight(5).typeText("90")
        reps(5).tap()
        let weightQuestion = app.alerts["Put 90 kg on the next sets?"]
        XCTAssertTrue(weightQuestion.waitForExistence(timeout: 5))
        XCTAssertTrue(weightQuestion.staticTexts["Sets 2 to 4 of Barbell Bench Press - Medium Grip."].exists)
        snap("Edit workout › Next sets?")
        weightQuestion.buttons["No, this set only"].tap()
        XCTAssertTrue(weightQuestion.waitForNonExistence(timeout: 5))
        XCTAssertEqual(weight(5).value as? String, "90")
        XCTAssertEqual(weight(6).value as? String, "80")

        // Not asked again for the weights of the exercise: a weight typed stays on its set.
        weight(7).tap()
        weight(7).typeText("85")
        reps(7).tap()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2))
        XCTAssertEqual(weight(8).value as? String, "80")

        // The reps are asked for on their own, going down too.
        reps(7).typeText("6")
        weight(7).tap()
        let repsQuestion = app.alerts["Put 6 reps on the next sets?"]
        XCTAssertTrue(repsQuestion.waitForExistence(timeout: 5))
        XCTAssertTrue(repsQuestion.staticTexts["Set 4 of Barbell Bench Press - Medium Grip."].exists)
        repsQuestion.buttons["Yes, the next sets"].tap()
        XCTAssertTrue(repsQuestion.waitForNonExistence(timeout: 5))
        XCTAssertEqual(reps(8).value as? String, "6")
        XCTAssertEqual(reps(6).value as? String, "8")
    }

    // A range of reps instead of one number, typed in two boxes; the warm-ups follow.
    @MainActor
    func testRepRange() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        app.buttons["Range"].firstMatch.tap()
        let least = { (set: Int) in app.textFields["Set \(set), Reps, minimum"] }
        let most = { (set: Int) in app.textFields["Set \(set), Reps, maximum"] }
        XCTAssertTrue(most(5).waitForExistence(timeout: 5))
        XCTAssertEqual(least(5).value as? String, "8")
        try app.auditScreen()
        snap("Edit workout › Rep range")

        most(5).tap()
        most(5).typeText("10")
        app.textFields["Set 5, kilograms"].tap()
        let question = app.alerts["Put 10 reps on the next sets?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Yes, the next sets"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertEqual(most(8).value as? String, "10")
        XCTAssertEqual(least(1).value as? String, "10")
        XCTAssertEqual(most(1).value as? String, "12")
        snap("Edit workout › Rep range, filled in")

        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Push A"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "4 × 8–10 · 80 kg").waitForExistence(timeout: 5))
    }

    // An exercise this device does not have: said so on the page; replaced while editing, with its sets.
    @MainActor
    func testMissingExercise() throws {
        let app = launch(language: "en", locale: "en_GB")
        let folder = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Mobility")).firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        folder.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Morning mobility")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Morning mobility"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Missing exercise").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Replace"].exists)
        snap("Workout › Missing exercise")

        app.buttons["More actions"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit workout"].waitForExistence(timeout: 5))
        let replace = app.buttons["Replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        try app.auditScreen()
        snap("Edit workout › Missing exercise")
        replace.tap()
        XCTAssertTrue(app.navigationBars["Replace"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "are kept.").exists)
        app.searchFields.firstMatch.tap()
        // Searched with the key of the keyboard, which puts it away: the exercise found is not under it.
        app.searchFields.firstMatch.typeText("plank\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let plank = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Plank,")).firstMatch
        XCTAssertTrue(plank.waitForExistence(timeout: 30))
        snap("Edit workout › Replace")
        plank.tap()
        XCTAssertTrue(app.navigationBars["Edit workout"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Replace"].exists)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Morning mobility"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Plank").waitForExistence(timeout: 5))
        XCTAssertFalse(app.element(containing: "Missing exercise").exists)
    }

    @MainActor
    func testDiscardChanges() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        let name = app.textFields["Workout name"]
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        name.typeText(" heavy")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard Changes"].waitForExistence(timeout: 5))
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.navigationBars["Push A"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testReorder() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        let bench = app.handle("Move Barbell Bench Press - Medium Grip")
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        // Held and taken to the bottom of the screen: last.
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92))
        bench.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.3, thenDragTo: bottom)
        let handles = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (label BEGINSWITH %@)", "Move ", "Move the superset"))
        let order = handles.allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }.map(\.label)
        XCTAssertEqual(order.last, "Move Barbell Bench Press - Medium Grip")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        snap("Edit workout, reordered")
    }

    // Held near the bottom of the screen, an exercise scrolls the page down, longer than the screen at the largest text.
    @MainActor
    func testReorderScrolls() throws {
        let app = launch(language: "en", locale: "en_GB", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.openWorkoutEditor()
        let name = app.textFields["Workout name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let top = name.frame.minY
        let bench = app.handle("Move Barbell Bench Press - Medium Grip")
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97))
        bench.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.3, thenDragTo: bottom, withVelocity: .default, thenHoldForDuration: 3)
        snap("Edit workout, scrolled by an exercise held")
        XCTAssertLessThan(name.frame.minY, top - 100, "Name field from \(top) to \(name.frame.minY)")
    }

    @MainActor
    func testAddExercises() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openWorkoutEditor()
        let add = app.buttons["Add an exercise"]
        // Made with the rest of the screen, but under it.
        for _ in 0..<6 where !add.isHittable {
            app.swipeUp()
        }
        add.tap()
        XCTAssertTrue(app.navigationBars["Add exercises"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["877 exercises"].waitForExistence(timeout: 30))
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("barbell curl")
        let curl = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Barbell Curl,")).firstMatch
        XCTAssertTrue(curl.waitForExistence(timeout: 5))
        curl.tap()
        if !curl.isSelected {
            // The first tap only put the keyboard away.
            curl.tap()
        }
        XCTAssertTrue(curl.isSelected)
        snap("Add exercises")
        app.buttons["Add 1"].tap()
        XCTAssertTrue(app.element(containing: "6 exercises").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Remove Barbell Curl"].exists)
    }

    @MainActor
    func testNewWorkout() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.navigationBars["Workouts"].buttons["Add"].tap()
        app.buttons["New workout"].tap()
        XCTAssertTrue(app.navigationBars["New workout"].waitForExistence(timeout: 5))
        // No name yet.
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        XCTAssertTrue(app.element(containing: "0 exercises").exists)
        // No keyboard until the name is touched: then with Done above it.
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        try app.auditScreen()
        snap("New workout")
        let name = app.textFields["Workout name"]
        name.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))

        // Return closes the keyboard too.
        name.tap()
        name.typeText("Legs B\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Add an exercise"].tap()
        XCTAssertTrue(app.staticTexts["877 exercises"].waitForExistence(timeout: 30))
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("full squat")
        let squat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Barbell Full Squat,")).firstMatch
        XCTAssertTrue(squat.waitForExistence(timeout: 5))
        squat.tap()
        if !squat.isSelected {
            // The first tap only put the keyboard away.
            squat.tap()
        }
        app.buttons["Add 1"].tap()
        XCTAssertTrue(app.element(containing: "1 exercise").waitForExistence(timeout: 5))
        snap("New workout, filled in")
        app.buttons["Save"].tap()

        // Last on the page, with its exercise.
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Legs B")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("1 exercise"))
    }

    @MainActor
    func testEditorInFrench() throws {
        let app = launch(language: "fr", locale: "fr_FR")
        app.openPushA()
        app.buttons["Plus d’actions"].tap()
        app.buttons["Modifier"].tap()
        XCTAssertTrue(app.navigationBars["Modifier la séance"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "5 exercices · 1 superset").exists)
        XCTAssertTrue(app.buttons["Série 1"].exists)
        snap("Modifier la séance")
        app.swipeUp()
        snap("Modifier la séance, défilé")
        app.swipeUp()
        snap("Modifier la séance, fin")
    }

    @MainActor
    func testEditorWithLargestText() throws {
        let app = launch(language: "en", locale: "en_GB", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.openWorkoutEditor()
        snap("Edit workout, largest text")
        app.swipeUp()
        snap("Edit workout, largest text, scrolled")
        try app.auditScreen()
        // Lower down too, past the table of the bench press.
        for _ in 0..<4 {
            app.swipeUp()
        }
        try app.auditScreen()
        snap("Edit workout, largest text, end")
    }
}

extension XCUIApplication {
    // The editor of Push A, from its page.
    @MainActor
    func openWorkoutEditor() {
        openPushA()
        buttons["More actions"].tap()
        buttons["Edit"].tap()
        XCTAssertTrue(navigationBars["Edit workout"].waitForExistence(timeout: 5))
        // The exercises are read from the library, installed in the background at launch.
        XCTAssertTrue(handle("Move Barbell Bench Press - Medium Grip").waitForExistence(timeout: 30))
    }

    // The handle moving an exercise or a superset.
    @MainActor
    func handle(_ label: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
}
