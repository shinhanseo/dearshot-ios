import XCTest

final class CompositionFlowTests: XCTestCase {
    @MainActor
    func testAppliesCompositionFromLiveCatalog() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This catalog smoke test runs without camera hardware on the simulator.")
        #else
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let catalog = app.buttons["composition-picker"]
        XCTAssertTrue(catalog.waitForExistence(timeout: 10))
        catalog.tap()

        let firstCard = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "composition-card-")
        ).firstMatch
        XCTAssertTrue(firstCard.waitForExistence(timeout: 15))
        firstCard.tap()

        let apply = app.buttons["apply-composition"]
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        apply.tap()

        let example = app.buttons["composition-example"]
        XCTAssertTrue(example.waitForExistence(timeout: 15))
        example.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()

        let adjust = app.buttons["Adjust guide"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        adjust.tap()
        XCTAssertTrue(app.buttons["Reset"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(adjust.exists)
        #endif
    }
}
