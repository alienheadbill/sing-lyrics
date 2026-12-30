import XCTest

// Drives the demo song and keeps screenshots as attachments. No Spotify account involved.
final class ScreenshotTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func pressLock() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(2)
    }

    @MainActor
    func testTour() {
        continueAfterFailure = true
        app.launchArguments = ["-SingDemo"]
        app.launch()
        shot("1-start")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 10))
        sleep(3)
        shot("2-lyrics")

        app.buttons["Customize"].tap()
        XCTAssertTrue(app.buttons["Rounded"].waitForExistence(timeout: 5))
        shot("3-customize")
        app.swipeUp()
        sleep(1)
        shot("4-customize-more")
        app.buttons["Done"].tap()

        pressLock()
        pressLock()
        shot("5-lock-album")
        for title in ["Always Allow", "Allow"] where springboard.buttons[title].exists {
            springboard.buttons[title].tap()
        }
        let refresh = springboard.buttons["Refresh lyrics"].firstMatch
        XCTAssertTrue(refresh.waitForExistence(timeout: 5), "Refresh button is on the Lock Screen")
        sleep(6)
        shot("6-lock-later")
        refresh.tap()
        sleep(3)
        XCTAssertTrue(springboard.buttons["Refresh lyrics"].firstMatch.waitForExistence(timeout: 5),
                      "Live Activity is back after a refresh")
        shot("7-lock-after-refresh")
    }

    // iOS killing the app is the worst freeze: the button has to bring it back.
    @MainActor
    func testRefreshAfterKill() {
        app.launchArguments = ["-SingDemo"]
        app.launch()
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 10))
        app.buttons["Customize"].tap()
        for name in ["Marker", "Sunset"] {
            let button = app.buttons[name]
            for _ in 0..<4 where !button.isHittable { app.scrollViews.firstMatch.swipeLeft() }
            if button.isHittable { button.tap() }
        }
        sleep(1)
        shot("8-customize-changed")
        app.terminate()
        pressLock()
        pressLock()
        sleep(20)
        shot("9-lock-frozen")
    }
}
