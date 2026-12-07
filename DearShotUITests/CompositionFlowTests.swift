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

        let onboarding = app.buttons["onboarding-continue"]
        if onboarding.waitForExistence(timeout: 2) { onboarding.tap() }
        let guest = app.buttons["continue-as-guest"]
        if guest.waitForExistence(timeout: 3) { guest.tap() }

        let catalog = app.buttons["composition-picker"]
        XCTAssertTrue(catalog.waitForExistence(timeout: 10))
        catalog.tap()

        let firstCard = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "composition-card-")
        ).firstMatch
        XCTAssertTrue(firstCard.waitForExistence(timeout: 15))
        let locations = app.buttons["composition-locations"]
        locations.tap()
        let waterfront = app.buttons["composition-location-waterfront"]
        XCTAssertTrue(waterfront.waitForExistence(timeout: 5))
        waterfront.tap()
        attachScreen("01-Catalog")
        firstCard.tap()

        let apply = app.buttons["apply-composition"]
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        attachScreen("02-Composition")
        apply.tap()

        let example = app.buttons["composition-example"]
        let readyToOpen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: example)
        XCTAssertEqual(XCTWaiter.wait(for: [readyToOpen], timeout: 15), .completed)
        example.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()

        let adjust = app.buttons["guide-subject"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        adjust.tap()
        XCTAssertTrue(app.buttons["Reset"].exists)
        app.buttons["Reset"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(adjust.exists)
        XCTAssertFalse(app.buttons["Reset"].exists)
        XCTAssertFalse(app.buttons["Hide guide"].exists)
        catalog.tap()
        let another = app.buttons["Choose another composition"]
        XCTAssertTrue(another.waitForExistence(timeout: 5))
        attachScreen("03-Current")
        another.tap()
        XCTAssertTrue(locations.waitForExistence(timeout: 5))
        #endif
    }
    @MainActor
    func testGuestCanContinueFromWelcome() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "--reset-welcome",
        ]
        app.launch()

        let onboarding = app.buttons["onboarding-continue"]
        XCTAssertTrue(onboarding.waitForExistence(timeout: 5))
        onboarding.tap()
        let guest = app.buttons["continue-as-guest"]
        XCTAssertTrue(guest.waitForExistence(timeout: 5))
        guest.tap()
        XCTAssertTrue(app.buttons["composition-picker"].waitForExistence(timeout: 5))
        app.buttons["My page"].tap()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["AI analysis"].exists)
        XCTAssertTrue(app.buttons["Photos from this session"].exists)
        XCTAssertFalse(app.buttons["Delete account"].exists)
        app.buttons["Photos from this session"].tap()
        XCTAssertTrue(app.staticTexts["No photos yet"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
