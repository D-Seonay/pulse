import XCTest

final class OnboardingFlowUITests: XCTestCase {
    private static let maxSwipes = 6

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOnboardingReachesTheFirstScoreThenToday() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        // In-memory store, simulated Health (« goodNight » night), clock frozen on Monday, November 2, 2026.
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T08:00:00+01:00",
            // Texts in French, whatever the simulator's language (the catalogs also have English, #95).
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        // The welcome content appears only once the model has started: we wait for the button.
        tapWhenHittable(app.buttons["onboarding.welcome.start"], in: app, timeout: 10)
        tapWhenHittable(app.buttons["onboarding.health.allow"], in: app)
        tapWhenHittable(app.buttons["onboarding.profile.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.goals.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.constraints.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.program.adopt"], in: app)

        // The dial carries the identifier and the « texte statique » trait: it is exposed as `staticText`.
        let calibrationScore = app.staticTexts["onboarding.calibration.score"]
        XCTAssertTrue(calibrationScore.waitForExistence(timeout: 15))
        // The dial says the score and the category as one element (VoiceOver): the label contains the category name.
        XCTAssertTrue(calibrationScore.label.localizedCaseInsensitiveContains("forme optimale"))

        // The UI test wiring declines notifications: the first tap turns the switch off and says so under it, the screen
        // stays open, and the second tap finishes without asking again.
        tapWhenHittable(app.buttons["onboarding.calibration.finish"], in: app)
        let declinedNote = app.descendants(matching: .any).matching(identifier: "onboarding.calibration.notificationNote")
        XCTAssertTrue(declinedNote.firstMatch.waitForExistence(timeout: 5), "No note after the declined notification")
        tapWhenHittable(app.buttons["onboarding.calibration.finish"], in: app)

        // Same dial as on calibration: `staticText` thanks to the trait added on the gauge.
        XCTAssertTrue(app.staticTexts["today.score"].waitForExistence(timeout: 15))
        // The session title has the « en-tête » trait: we query `.any` so as not to depend on the type
        // under which XCTest reports a header (`staticText` or `other`).
        let sessionTitle = app.descendants(matching: .any).matching(identifier: "today.session.title").firstMatch
        XCTAssertTrue(sessionTitle.waitForExistence(timeout: 5))
    }

    /// Waits for the element, scrolls it up until it is hittable (at most `maxSwipes` times), then taps it.
    @MainActor
    private func tapWhenHittable(_ element: XCUIElement, in app: XCUIApplication, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Element not found: \(element)")
        var swipes = 0
        while !element.isHittable, swipes < Self.maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "Element not hittable after \(swipes) swipes: \(element)")
        element.tap()
    }
}
