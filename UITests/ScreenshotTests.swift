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

    // The app picks a song up again by itself when a Live Activity is still showing.
    private func launchPlaying() {
        app.launchArguments = ["-SingDemo"]
        app.launch()
        if app.buttons["Start"].waitForExistence(timeout: 4) { app.buttons["Start"].tap() }
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10))
        sleep(3)
    }

    private func showLockScreen() {
        pressLock()
        pressLock()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        let always = springboard.buttons["Always Allow"]
        if always.waitForExistence(timeout: 2) { always.tap() }
        sleep(2)
    }

    private var refresh: XCUIElement { springboard.buttons["Refresh lyrics"].firstMatch }
    private var stopped: XCUIElement { springboard.buttons["Lyrics stopped. Refresh lyrics"].firstMatch }

    @MainActor
    func testLockScreen() {
        launchPlaying()
        shot("1-lyrics")
        showLockScreen()
        XCTAssertTrue(refresh.waitForExistence(timeout: 5), "Refresh button is on the Lock Screen")
        shot("2-lock")
        sleep(6)
        shot("3-lock-next-line")
        refresh.tap()
        sleep(4)
        XCTAssertTrue(refresh.waitForExistence(timeout: 5), "Live Activity is back after a refresh")
        shot("4-lock-after-refresh")
        XCUIDevice.shared.press(.home)
        sleep(2)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2)
        sleep(1)
        shot("4-dynamic-island")
    }

    // iOS killing the app is the worst freeze: the button has to bring it back.
    @MainActor
    func testRefreshAfterKill() {
        launchPlaying()
        app.buttons["Customize"].firstMatch.tap()
        for name in ["Futura", "Sunset"] { app.buttons[name].tap() }
        sleep(1)
        shot("5-customize")
        app.collectionViews.firstMatch.swipeUp()
        sleep(1)
        shot("6-customize-more")
        app.buttons["Done"].tap()
        showLockScreen()
        shot("7-lock-themed")
        app.terminate()
        XCTAssertTrue(stopped.waitForExistence(timeout: 170), "A frozen Live Activity says so")
        shot("8-lock-stopped")
        if stopped.exists { stopped.tap() } else { refresh.tap() }
        sleep(15)
        shot("9-lock-revived")
        XCTAssertTrue(refresh.waitForExistence(timeout: 5) && !stopped.exists, "Refresh revives a killed app")
        sleep(25)
        shot("10-lock-still-running")
        XCTAssertFalse(stopped.exists, "Lyrics keep moving after the refresh")
    }
}
