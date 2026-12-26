import XCTest

/// Xcode's automatic accessibility audit (`performAccessibilityAudit`) on every main screen: the five tabs, the
/// live session and its recap. It complements the manual check (`docs/app-store/verification-accessibilite.md`): it
/// catches missing labels, targets that are too small, clipped texts and contrasts, not the reading order nor
/// the quality of the spoken sentences. The maintainer runs it.
final class AccessibilityAuditUITests: XCTestCase {
    private static let maxSwipes = 6

    /// The findings still to fix (#356), counted per screen and per kind: one more fails the test. Lower a count with its fix.
    /// « Text clipped » means a text that may be cut at a larger Dynamic Type size, accessibility sizes included: the one on
    /// Profile is « Poids et corps », which wraps there; only keeping it on one line silences the audit, and it would then
    /// overflow the card. The hit areas are SwiftUI accessibility nodes, not buttons: every control of the screen is 44 pt.
    private static let knownFindings = [
        "Train: Text clipped": 3,
        "Profile: Text clipped": 1,
        "Live session: Hit area is too small": 4
    ]

    /// What the audits found on all screens, one line per finding, grouped by screen and kind (the keys of `knownFindings`).
    @MainActor private var findings: [String: [String]] = [:]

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
        try audit(app, screen: "Today")

        // Session (the tab that trains): the « Séance libre » entry is also used further down.
        openTab("Séance", in: app)
        XCTAssertTrue(app.buttons["train.free"].waitForExistence(timeout: 10))
        try audit(app, screen: "Train")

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
        try audit(app, screen: "Profile")

        // The planned session: the live screen, then the recap. The recap needs a validated set: without one, « Terminer »
        // offers to give the session up instead (#205).
        openTab("Aujourd'hui", in: app)
        tapWhenHittable(app.buttons["today.session.start"], in: app, timeout: 15)
        XCTAssertTrue(app.buttons["live.finish"].waitForExistence(timeout: 15))
        try audit(app, screen: "Live session")
        validateFirstSet(in: app)
        tapWhenHittable(app.buttons["live.finish"], in: app)
        tapWhenHittable(app.buttons["Terminer quand même"], in: app)
        XCTAssertTrue(app.buttons["recap.later"].waitForExistence(timeout: 15))
        try audit(app, screen: "Session recap")
        continueAfterFailure = true

        for (kind, lines) in findings.sorted(by: { $0.key < $1.key }) {
            let known = Self.knownFindings[kind, default: 0]
            XCTAssertLessThanOrEqual(lines.count, known, "\(kind), \(known) known:\n" + lines.joined(separator: "\n"))
        }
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
        // The UI test wiring declines notifications: the first tap turns the switch off and says so under it, the screen
        // stays open, and the second tap finishes without asking again.
        tapWhenHittable(app.buttons["onboarding.calibration.finish"], in: app)
        let declinedNote = app.descendants(matching: .any).matching(identifier: "onboarding.calibration.notificationNote")
        XCTAssertTrue(declinedNote.firstMatch.waitForExistence(timeout: 5), "No note after the declined notification")
        tapWhenHittable(app.buttons["onboarding.calibration.finish"], in: app)
    }

    /// Taps the tab by its name (the tab bar collapses on scroll: `tapWhenHittable` makes it reappear).
    @MainActor
    private func openTab(_ name: String, in app: XCUIApplication) {
        tapWhenHittable(app.tabBars.buttons[name], in: app, timeout: 10)
    }

    /// Without any history, the first check opens the keypad: a weight, the reps, then the check validates the set.
    @MainActor
    private func validateFirstSet(in app: XCUIApplication) {
        let check = app.buttons["live.exercise.0.set.0.check"]
        tapWhenHittable(check, in: app, timeout: 15)
        for key in ["6", "0", "next", "8"] {
            tapWhenHittable(app.buttons["live.key.\(key)"], in: app)
        }
        app.buttons["Fermer le clavier"].tap()
        XCTAssertTrue(app.buttons["live.key.next"].waitForNonExistence(timeout: 5), "The keypad stays open")
        tapWhenHittable(check, in: app)
        let validated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "validée"), object: check)
        XCTAssertEqual(XCTWaiter().wait(for: [validated], timeout: 10), .completed, "The first set is not validated")
    }

    // MARK: Audit

    /// Runs every audit type on the displayed screen and keeps the findings: the test reports the whole list at the end, since
    /// stopping at the first one would cost a full run per finding. An audit that runs out of time is tried once more: on a
    /// CI runner, the live session (its duration ticks every second) once took longer than the audit allows.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        do {
            try auditOnce(app, screen: screen)
        } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            print("Accessibility audit: \(screen): out of time, once more")
            try auditOnce(app, screen: screen)
        }
    }

    @MainActor
    private func auditOnce(_ app: XCUIApplication, screen: String) throws {
        try XCTContext.runActivity(named: "Accessibility audit: \(screen)") { _ in
            var unnamedKinds: XCUIAccessibilityAuditType = []
            // Kept apart until the audit completes: an attempt that runs out of time does not count its findings twice.
            var screenFindings: [String: [String]] = [:]
            try app.performAccessibilityAudit { issue in
                // Without an element (one the audit cannot hand over, often inside a combined container), the detailed
                // description is all there is.
                let name = issue.element.map { "\"\($0.label)\" [\($0.identifier)] \($0.frame)" }
                    ?? "no element (\(issue.detailedDescription))"
                let kind = "\(screen): \(issue.compactDescription)"
                // Printed at once: a later step that fails does not lose them.
                print("Accessibility finding: \(kind): \(name)")
                // Two kinds are reported without failing the test: contrast, which the audit also flags on white over the
                // black button (`PaletteTests` computes the real ratios), and « partially unsupported » text sizes, flagged
                // on labels that use a text style.
                if issue.auditType != .contrast, !issue.compactDescription.contains("partially unsupported") {
                    screenFindings[kind, default: []].append(name)
                    if issue.element == nil { unnamedKinds.insert(issue.auditType) }
                }
                return true
            }
            findings.merge(screenFindings) { $0 + $1 }
            if unnamedKinds.contains(.hitRegion) { printSmallControls(in: app, screen: screen) }
        }
    }

    /// Helps find what an unnamed hit area finding is about: the hittable controls under 44 pt (43.5, for the rounding of
    /// frames: a 44 pt circle can measure 43.99999).
    @MainActor
    private func printSmallControls(in app: XCUIApplication, screen: String) {
        let controls = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", [
            XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.menuButton.rawValue,
            XCUIElement.ElementType.link.rawValue, XCUIElement.ElementType.textField.rawValue
        ])).allElementsBoundByIndex
        for control in controls where control.isHittable && (control.frame.width < 43.5 || control.frame.height < 43.5) {
            print("Accessibility small control: \(screen): \"\(control.label)\" [\(control.identifier)] \(control.frame)")
        }
    }

    // MARK: Helpers

    /// Waits for the element, then swipes up (`swipeUp`, which shows the content further down) until it is
    /// hittable, at most `maxSwipes` times, before tapping it.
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
