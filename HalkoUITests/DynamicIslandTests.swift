import XCTest

// The session seen from the Home Screen: the Dynamic Island held open, for a set then for a rest.
final class DynamicIslandTests: XCTestCase {
    @MainActor
    func testDynamicIsland() throws {
        let app = launch(language: "fr", locale: "fr_FR")
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Push A ·")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        banner.tap()
        let validate = app.buttons["Valider la série"]
        XCTAssertTrue(validate.waitForExistence(timeout: 30))
        openIsland(of: app)
        snap("Dynamic Island, set")

        app.activate()
        XCTAssertTrue(validate.waitForExistence(timeout: 10))
        validate.tap()
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 5))
        openIsland(of: app)
        snap("Dynamic Island, rest")
    }

    // On the Home Screen, the island touched and held at the top of the screen.
    @MainActor
    private func openIsland(of app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        // The Live Activity in the island, a moment after leaving the app.
        Thread.sleep(forTimeInterval: 2)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).press(forDuration: 1.2)
        Thread.sleep(forTimeInterval: 1)
    }
}
