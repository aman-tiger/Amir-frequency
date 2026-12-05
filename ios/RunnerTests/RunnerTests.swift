import XCTest

class RunnerTests: XCTestCase {
  func testColdLaunchAndForegroundReturn() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()

    // A fresh simulator must reach the real Dart onboarding, not just a live
    // native process or LaunchScreen. No SDK/entitlement mocks or bypass flags.
    let title = app.staticTexts["What brought you here?"]
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let deadline = Date().addingTimeInterval(120)
    while !title.exists && Date() < deadline {
      XCTAssertEqual(app.state, .runningForeground, "Application exited during startup")
      let alert = springboard.alerts.firstMatch
      if alert.exists {
        let deny = alert.buttons.matching(
          NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow", "Ask App Not to Track"])
        ).firstMatch
        if deny.exists { deny.tap() }
      }
      _ = title.waitForExistence(timeout: 1)
    }
    XCTAssertTrue(title.exists, "Real onboarding did not appear within 120 seconds")
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Real onboarding after cold launch"
    screenshot.lifetime = .keepAlways
    add(screenshot)

    // A Home press can be consumed by a late system permission sheet. Opening
    // another real application deterministically takes Runner out of foreground.
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    settings.launch()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 20))
    let backgroundScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    backgroundScreenshot.name = "System screen during background transition"
    backgroundScreenshot.lifetime = .keepAlways
    add(backgroundScreenshot)
    XCTAssertTrue(
      app.wait(for: .runningBackground, timeout: 20) || app.state == .runningBackgroundSuspended,
      "Runner did not enter background; actual state: \(app.state.rawValue)"
    )
    app.activate()
    XCTAssertTrue(title.waitForExistence(timeout: 20))
    XCTAssertEqual(app.state, .runningForeground)

    // Relaunch without clearing the sandbox: local storage must remain usable.
    app.terminate()
    app.launch()
    XCTAssertTrue(title.waitForExistence(timeout: 30))
    XCTAssertEqual(app.state, .runningForeground)
  }
}
