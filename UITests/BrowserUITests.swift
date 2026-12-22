import XCTest

final class BrowserUITests: XCTestCase {
    private let app = XCUIApplication()
    private let privacyURL = "https://gtappinfo.top/a-vdm-30/privacy-policy/"

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-simulate-entry-timeout"]
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private func launchSaved(_ address: String) {
        let entry = Data(#"{"address":"\#(address)","token":"test"}"#.utf8)
        let encoded = entry.map { String(format: "%02x", $0) }.joined()
        app.launchArguments += ["-savedEntry", "<" + encoded + ">"]
        app.launch()
    }

    private func assertFullScreen(_ browser: XCUIElement, landscape: Bool) {
        let window = app.windows.firstMatch
        let settled = NSPredicate { _, _ in
            let frame = window.frame
            return !frame.isEmpty && (frame.width > frame.height) == landscape && frame == browser.frame
        }
        let expectation = XCTNSPredicateExpectation(predicate: settled, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 12), .completed,
                       "Web view \(browser.frame), window \(window.frame)")
    }

    func testPolicyStaysVisibleAndGameReturnsToPortrait() {
        app.launch()
        let policy = app.buttons["privacyPolicy"]
        XCTAssertTrue(policy.waitForExistence(timeout: 15))
        XCTAssertTrue(policy.isHittable)
        XCTAssertEqual(policy.label, "Privacy Policy")
        XCTAssertGreaterThanOrEqual(policy.frame.height, 44)
        let initialPosition = policy.frame
        app.swipeUp()
        XCTAssertEqual(policy.frame, initialPosition)
        policy.tap()
        let browser = app.webViews[privacyURL]
        XCTAssertTrue(browser.waitForExistence(timeout: 12))
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            assertFullScreen(browser, landscape: orientation.isLandscape)
            XCTAssertTrue(app.buttons["closePolicy"].isHittable)
        }
        app.buttons["closePolicy"].tap()
        XCTAssertTrue(policy.waitForExistence(timeout: 8))
        app.swipeDown()
        app.buttons["Choose a level"].tap()
        XCTAssertTrue(app.navigationBars["Levels"].waitForExistence(timeout: 8))
        XCTAssertFalse(policy.exists)
        let game = app.windows.firstMatch.frame
        XCTAssertLessThan(game.width, game.height)
    }

    func testAutomaticBrowserHasNoCloseButton() {
        launchSaved(privacyURL)
        let browser = app.webViews[privacyURL]
        XCTAssertTrue(browser.waitForExistence(timeout: 12))
        XCUIDevice.shared.orientation = .landscapeRight
        assertFullScreen(browser, landscape: true)
        XCTAssertFalse(app.buttons["closePolicy"].exists)
        XCTAssertFalse(app.buttons["privacyPolicy"].exists)
    }

    func testLoadFailureAllowsRetryAndGame() {
        launchSaved("https://127.0.0.1:1/unreachable")
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["closePolicy"].exists)
        retry.tap()
        let game = app.buttons["Open game"]
        XCTAssertTrue(game.waitForExistence(timeout: 15))
        game.tap()
        XCTAssertTrue(app.buttons["privacyPolicy"].waitForExistence(timeout: 12))
    }
}
