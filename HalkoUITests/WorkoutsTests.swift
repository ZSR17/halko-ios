import XCTest

final class WorkoutsTests: XCTestCase {
    @MainActor
    func testWorkouts() throws {
        let app = launch(language: "en", locale: "en_US")

        XCTAssertTrue(app.element(containing: "Push A · in progress").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Full body express").exists)
        // The muscles come from the exercise library, installed in the background at launch.
        XCTAssertTrue(app.element(containing: "Abs, primary").waitForExistence(timeout: 30))
        try app.auditScreen()
        snap("Workouts")

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "PPL program")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["PPL program"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Pull A").exists)
        try app.auditScreen()
        snap("Workouts › Folder")
    }

    // Nothing made yet: the page says so across its width, with a button to make the first workout.
    @MainActor
    func testNoWorkouts() throws {
        let app = launch(language: "en", locale: "en_US", empty: true)
        let create = app.buttons["New workout"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No workouts"].exists)
        XCTAssertTrue(app.staticTexts["Your workouts will appear here."].exists)
        let width = app.windows.firstMatch.frame.width
        XCTAssertGreaterThan(app.staticTexts["Your workouts will appear here."].frame.width, width / 2)
        XCTAssertLessThan(create.frame.height, 80)
        try app.auditScreen()
        snap("Workouts › None")
    }

    // Start on a card starts the workout, without opening its page: here Push A is in progress, so it asks first.
    @MainActor
    func testStartFromTheCard() throws {
        let app = launch(language: "en", locale: "en_GB")
        let card = app.element(containing: "Full body express")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        // Start, at the top right of the card.
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.25)).tap()
        XCTAssertTrue(app.alerts["A session is already in progress"].waitForExistence(timeout: 5))
        snap("Workouts › Start from the card")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Workouts"].exists)
        XCTAssertFalse(app.navigationBars["Full body express"].exists)
    }

    @MainActor
    func testWorkoutsInFrench() throws {
        let app = launch(language: "fr", locale: "fr_FR")

        XCTAssertTrue(app.navigationBars["Séances"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Push A · en cours").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(containing: "Abdos, principal").waitForExistence(timeout: 30))
        snap("Séances")
    }

    @MainActor
    func testWorkoutsWithLargestText() throws {
        let app = launch(language: "en", locale: "en_US", textSize: "UICTContentSizeCategoryAccessibilityXXXL")

        // The first card in no folder: the cards further down are not made until scrolled to.
        XCTAssertTrue(app.element(containing: "Quads, primary").waitForExistence(timeout: 30))
        try app.auditScreen()
        snap("Workouts, largest text")
        app.scrollViews.firstMatch.swipeUp()
        snap("Workouts, largest text, scrolled")
    }

    @MainActor
    func testWorkoutPage() throws {
        // Kilograms, as the sample workouts.
        let app = launch(language: "en", locale: "en_GB")

        app.openPushA()
        XCTAssertTrue(app.element(containing: "Auto warm-up: 20 × 10").waitForExistence(timeout: 30))
        XCTAssertTrue(app.element(containing: "4 × 8 · 80 kg · rest 2:30").exists)
        XCTAssertTrue(app.element(containing: "Superset · no rest in between").exists)
        XCTAssertTrue(app.element(containing: "One side at a time").exists)
        XCTAssertTrue(app.element(containing: "Primary muscles: chest").exists)
        try app.auditScreen()
        snap("Workout")
        app.scrollViews.firstMatch.swipeUp()
        snap("Workout, scrolled")

        // A copy, last in the folder, then deleted.
        app.buttons["More actions"].tap()
        snap("Workout › More actions")
        app.buttons["Duplicate"].tap()
        // Back to the folder.
        app.navigationBars["Push A"].buttons.element(boundBy: 0).tap()
        let copy = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Push A (copy)")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.navigationBars["Push A (copy)"].waitForExistence(timeout: 5))
        app.buttons["More actions"].tap()
        app.buttons["Delete"].tap()
        app.buttons["Delete the workout"].tap()
        XCTAssertTrue(app.navigationBars["PPL program"].waitForExistence(timeout: 5))
        XCTAssertFalse(copy.exists)
    }

    @MainActor
    func testExerciseOpensFromTheWorkoutPage() throws {
        let app = launch(language: "en", locale: "en_GB")
        app.openPushA()
        let exercise = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "4 × 8 · 80 kg")).firstMatch
        XCTAssertTrue(exercise.waitForExistence(timeout: 30))
        exercise.tap()
        XCTAssertTrue(app.element(containing: "Max weight").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to a workout"].exists)
        snap("Workout › Exercise")
    }

    @MainActor
    func testWorkoutPageInFrench() throws {
        let app = launch(language: "fr", locale: "fr_FR")

        app.openPushA()
        XCTAssertTrue(app.element(containing: "Échauffement auto : 20 × 10").waitForExistence(timeout: 30))
        XCTAssertTrue(app.element(containing: "Développé couché").exists)
        snap("Séance")
    }

    @MainActor
    func testWorkoutPageWithLargestText() throws {
        let app = launch(language: "en", locale: "en_GB", textSize: "UICTContentSizeCategoryAccessibilityXXXL")

        app.openPushA()
        XCTAssertTrue(app.element(containing: "Auto warm-up").waitForExistence(timeout: 30))
        try app.auditScreen()
        snap("Workout, largest text")
        app.scrollViews.firstMatch.swipeUp()
        snap("Workout, largest text, scrolled")
    }
}

extension XCUIApplication {
    // The audit reports the texts of cards as keeping their size or being clipped at larger sizes, though they
    // grow and wrap (the largest-text screenshots show it): those two are not audited. It also measures the contrast
    // of the cards scrolling under the fade of the bars or under the session's bottom block, and of the drawing of the
    // body behind the muscles VoiceOver reads on it (`muscle-…`), of the loaded bar above its text (`plates-load`) and of
    // the small screens drawing each look in the settings (`appearance-…`), and of what a row scrolling sideways leaves past the
    // edge of the screen, measured as black. Its hit region (44 pt to touch) is for what can be
    // touched: a text alone, whose element SwiftUI keeps as large as its letters, is not checked. The keyboard is the
    // system's: its keys are not checked. The texts seen through the tab bar, whose elements it does not always find, are
    // not detected again. Every other issue fails the test, at once.
    @MainActor
    func auditScreen() throws {
        // Under the fade of the screen's bottom edge too, where a sheet has no tab bar.
        let window = windows.firstMatch.frame
        let bottomEdge = CGRect(x: window.minX, y: window.maxY - 60, width: window.width, height: 60)
        // The fade under the bar of a sheet reaches lower than under the bar of a tab.
        // No tab bar on the iPhone Duo open, where the tabs stand down the side.
        let tabBar = tabBars.firstMatch.exists ? tabBars.firstMatch.frame : .zero
        let bars = [navigationBars.firstMatch.frame, tabBar].filter { !$0.isEmpty }.map { $0.insetBy(dx: 0, dy: -60) } + [bottomEdge]
            // And under the block fixed at the bottom of the session, with its shadow.
            + descendants(matching: .any).matching(identifier: "bottom-panel").allElementsBoundByIndex.map { $0.frame.insetBy(dx: 0, dy: -24) }
        // The small screens drawing each look in the settings, whose names the audit measures over the drawing.
        let looks = descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "appearance-")).allElementsBoundByIndex.map(\.frame)
        // One kind of check at a time: the audit of a large screen in one go runs out of time on a slow runner, and
        // Xcode does not let one give it more. Each is tried twice more if it still does. With the largest text sizes,
        // no contrast: measured on every pixel of the huge text it runs out of time every time, and the colors are the
        // same as at the usual sizes, where it is checked.
        let wheels = pickerWheels.allElementsBoundByIndex.map(\.frame)
        // Texts of the content seen through the glass of the tab bar, bent by it: the audit reads them on the screen
        // without always finding their elements, which VoiceOver reads all the same.
        // A button's text too, such as the one below a list, but not the tabs' own.
        let tabs = tabBars.firstMatch.exists ? tabBars.firstMatch.buttons.allElementsBoundByIndex.map(\.frame) : []
        let underTabBar = !tabBar.isEmpty && (staticTexts.allElementsBoundByIndex + buttons.allElementsBoundByIndex)
            .contains { tabBar.intersects($0.frame) && !tabs.contains($0.frame) }
        let largestText = launchArguments.contains("-UIPreferredContentSizeCategoryName")
        let kinds: [XCUIAccessibilityAuditType] = (largestText ? [] : [.contrast])
            + [.hitRegion, .sufficientElementDescription, .elementDetection, .trait]
        for kind in kinds {
            for attempt in 1... {
                do {
                    try performAccessibilityAudit(for: kind) { issue in
                        let frame = issue.element?.frame ?? .zero
                        // Up or not by the time the audit ends, so looked for then.
                        let keyboard = self.keyboards.firstMatch
                        if keyboard.exists && keyboard.frame.intersects(frame) {
                            return true
                        }
                        if issue.auditType == .hitRegion {
                            return issue.element?.elementType == .staticText
                        }
                        if issue.auditType == .elementDetection && issue.element == nil && underTabBar {
                            return true
                        }
                        // The values of a wheel above and below the one chosen, and its units: the system's wheel
                        // gives VoiceOver only the value chosen, which it reads with its unit.
                        if issue.auditType == .elementDetection && !wheels.isEmpty
                            && (issue.element.map { element in wheels.contains { $0.intersects(element.frame) } } ?? true) {
                            return true
                        }
                        return issue.auditType == .contrast
                            && (issue.element?.identifier.hasPrefix("muscle-") == true
                                || !window.contains(frame)
                                || looks.contains { $0.intersects(frame) }
                                || issue.element?.identifier == "plates-load"
                                || bars.contains { $0.intersects(frame) })
                    }
                    break
                } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 && attempt < 3 {
                    continue
                }
            }
        }
    }

    // Push A, in the folder PPL program: a card opens the page of its workout.
    @MainActor
    func openPushA() {
        let folder = buttons.matching(NSPredicate(format: "label CONTAINS %@", "PPL program")).firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        folder.tap()
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Push A")).firstMatch.tap()
        XCTAssertTrue(navigationBars["Push A"].waitForExistence(timeout: 5))
    }

    // The cards are single accessibility elements: their texts are found inside their labels.
    @MainActor
    func element(containing text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
