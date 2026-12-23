import XCTest

/// Xcode's automatic accessibility audit (`performAccessibilityAudit`) on every main screen: the five tabs, the
/// live session and its recap. It complements the manual check (`docs/app-store/verification-accessibilite.md`): it
/// catches missing labels, targets that are too small, clipped texts and contrasts, not the reading order nor
/// the quality of the spoken sentences. The maintainer runs it.
final class AccessibilityAuditUITests: XCTestCase {
    private static let maxSwipes = 6

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryMainScreenPassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        // Same arguments as `OnboardingFlowUITests`: in-memory store, simulated Health (« goodNight » night), clock frozen
        // on Monday, November 2, 2026.
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T08:00:00+01:00",
            // Texts in French, whatever the simulator's language (the catalogs also have English, #95).
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        completeOnboarding(in: app)

        // Today: the score dial is shown once onboarding is done.
        XCTAssertTrue(app.staticTexts["today.score"].waitForExistence(timeout: 15))
        try audit(app, screen: "Aujourd'hui")

        // Session (the tab that trains): the « Séance libre » entry is also used further down.
        openTab("Séance", in: app)
        XCTAssertTrue(app.buttons["train.free"].waitForExistence(timeout: 10))
        try audit(app, screen: "Séance")

        openTab("Planning", in: app)
        XCTAssertTrue(app.buttons["planning.today.start"].waitForExistence(timeout: 10)
            || app.descendants(matching: .any)["planning.today"].waitForExistence(timeout: 10))
        try audit(app, screen: "Planning")

        openTab("Stats", in: app)
        // The tab's title (`stats.screen`): it exists only on Stats, unlike a Planning scroll that is still there.
        XCTAssertTrue(app.descendants(matching: .any)["stats.screen"].waitForExistence(timeout: 10))
        try audit(app, screen: "Stats")

        openTab("Profil", in: app)
        // The profile header (`profile.screen`): specific to the Profile tab.
        XCTAssertTrue(app.descendants(matching: .any)["profile.screen"].waitForExistence(timeout: 10))
        try audit(app, screen: "Profil")

        // Free session: the live session screen, then the recap after « Terminer ».
        openTab("Séance", in: app)
        tapWhenHittable(app.buttons["train.free"], in: app)
        XCTAssertTrue(app.buttons["live.finish"].waitForExistence(timeout: 15))
        try audit(app, screen: "Séance en direct")

        // A free session has no planned set: « Terminer » leads straight to the recap, without confirmation.
        tapWhenHittable(app.buttons["live.finish"], in: app)
        XCTAssertTrue(app.buttons["recap.later"].waitForExistence(timeout: 15))
        try audit(app, screen: "Récap de séance")
    }

    // MARK: Flow

    @MainActor
    private func completeOnboarding(in app: XCUIApplication) {
        // The welcome content appears only once the model has started: we wait for the button.
        tapWhenHittable(app.buttons["onboarding.welcome.start"], in: app, timeout: 10)
        tapWhenHittable(app.buttons["onboarding.health.allow"], in: app)
        tapWhenHittable(app.buttons["onboarding.profile.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.goals.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.constraints.continue"], in: app)
        tapWhenHittable(app.buttons["onboarding.program.adopt"], in: app)
        XCTAssertTrue(app.staticTexts["onboarding.calibration.score"].waitForExistence(timeout: 15))
        tapWhenHittable(app.buttons["onboarding.calibration.finish"], in: app)
    }

    /// Taps the tab by its name (the tab bar collapses on scroll: `tapWhenHittable` makes it reappear).
    @MainActor
    private func openTab(_ name: String, in app: XCUIApplication) {
        tapWhenHittable(app.tabBars.buttons[name], in: app, timeout: 10)
    }

    // MARK: Audit

    /// Runs all audit types on the displayed screen, and names the screen in the failure message.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        try XCTContext.runActivity(named: "Audit d'accessibilité : \(screen)") { _ in
            try app.performAccessibilityAudit { issue in
                // The only discrepancy dropped: a contrast defect on a decorative element, that is, one with no text or action
                // (image or container without a label), like the « Argentique » dot halftone (`HalftoneField`, hidden from
                // VoiceOver), which has no information to read. The contrast of a text or a button, even on top of the
                // halftone, is still reported. Any other audit type is never dropped.
                guard issue.auditType == .contrast, let element = issue.element else { return false }
                return (element.elementType == .image || element.elementType == .other) && element.label.isEmpty
            }
        }
    }

    // MARK: Helpers

    /// Waits for the element, then swipes up (`swipeUp`, which shows the content further down) until it is
    /// hittable, at most `maxSwipes` times, before tapping it.
    @MainActor
    private func tapWhenHittable(_ element: XCUIElement, in app: XCUIApplication, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Élément introuvable : \(element)")
        var swipes = 0
        while !element.isHittable, swipes < Self.maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "Élément non touchable après \(swipes) défilements : \(element)")
        element.tap()
    }
}
