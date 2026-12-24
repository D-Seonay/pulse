import XCTest

final class LiveSessionResumeUITests: XCTestCase {
    private static let maxSwipes = 6

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// A Push session on Monday, November 2, 2026: two sets validated, forced quit, resume, last set, finish, recap.
    @MainActor
    func testCompleteSessionSurvivesAForcedQuit() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        // On-disk store and PPL profile created at the first launch: the second launch finds the session in progress.
        let arguments = [
            "-PulseStore", "disk",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T08:00:00+01:00",
            // Texts in French, whatever the simulator's language (the catalogs also have English, #95).
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launchArguments = arguments + ["-PulseResetStore", "YES"]
        app.launch()

        tapWhenHittable(app.buttons["today.session.start"], in: app, timeout: 15)
        // Without history, the bench press has no suggested load: the first check opens the keyboard.
        enterFirstSet(in: app, weight: [6, 0], reps: [8])
        let firstCheck = app.buttons["live.exercise.0.set.0.check"]
        tapWhenHittable(firstCheck, in: app)
        waitUntilValidated(firstCheck)
        // The first validated set is the reference for the following ones: a single tap validates the second.
        let secondCheck = app.buttons["live.exercise.0.set.1.check"]
        tapWhenHittable(secondCheck, in: app)
        waitUntilValidated(secondCheck)

        // Forced quit, then relaunch without erasing the store.
        app.terminate()
        app.launchArguments = arguments
        app.launch()

        tapWhenHittable(app.buttons["session.resume"], in: app, timeout: 15)
        XCTAssertTrue(firstCheck.waitForExistence(timeout: 10))
        waitUntilValidated(firstCheck, "Série 1 non validée après la reprise")
        waitUntilValidated(secondCheck, "Série 2 non validée après la reprise")

        let thirdCheck = app.buttons["live.exercise.0.set.2.check"]
        tapWhenHittable(thirdCheck, in: app)
        waitUntilValidated(thirdCheck)
        tapWhenHittable(app.buttons["live.finish"], in: app)
        // Planned sets remain: « Terminer quand même » confirms.
        tapWhenHittable(app.buttons["Terminer quand même"], in: app)
        tapWhenHittable(app.buttons["recap.save"], in: app, timeout: 15)

        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "today.session.done").firstMatch
            .waitForExistence(timeout: 15))
    }

    /// The full-screen rest timer (issue #184): validate a set, tap the banner's ring, the full screen opens,
    /// « Passer » stops the rest and goes back to the session.
    @MainActor
    func testRestFullScreenOpensFromTheRingAndSkipReturnsToTheSession() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        // An upcoming Monday: the rest starts from this fixed time and stays running until the wall clock has reached it
        // (with a past Monday, the banner would disappear on validation).
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2030-11-04T08:00:00+01:00",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        tapWhenHittable(app.buttons["today.session.start"], in: app, timeout: 15)
        enterFirstSet(in: app, weight: [6, 0], reps: [8])
        let firstCheck = app.buttons["live.exercise.0.set.0.check"]
        tapWhenHittable(firstCheck, in: app)
        waitUntilValidated(firstCheck)

        let ring = app.buttons["live.rest.ring"]
        XCTAssertTrue(ring.waitForExistence(timeout: 5), "Pas de bandeau de repos après la validation")
        ring.tap()
        let skip = app.buttons["live.restFull.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "Le plein écran ne s'est pas ouvert")
        XCTAssertTrue(app.buttons["live.restFull.close"].exists)
        skip.tap()

        XCTAssertTrue(skip.waitForNonExistence(timeout: 5), "Le plein écran reste ouvert après « Passer »")
        XCTAssertTrue(ring.waitForNonExistence(timeout: 5), "Le repos continue après « Passer »")
        XCTAssertTrue(app.buttons["live.exercise.0.set.1.check"].waitForExistence(timeout: 5))
    }

    /// The first set's check opens the keyboard on the load: we enter it, « Suivant » moves to the reps, which we enter
    /// too (any suggestion disappears at the first digit), then we close the keyboard so it does not cover the checks.
    @MainActor
    private func enterFirstSet(in app: XCUIApplication, weight: [Int], reps: [Int]) {
        tapWhenHittable(app.buttons["live.exercise.0.set.0.check"], in: app, timeout: 15)
        typeDigits(weight, in: app)
        tapKey("next", in: app)
        typeDigits(reps, in: app)
        let close = app.buttons["Fermer le clavier"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.buttons["live.key.next"].waitForNonExistence(timeout: 5), "Le clavier reste ouvert")
    }

    @MainActor
    private func typeDigits(_ digits: [Int], in app: XCUIApplication) {
        digits.forEach { tapKey("\($0)", in: app) }
    }

    @MainActor
    private func tapKey(_ name: String, in app: XCUIApplication) {
        let key = app.buttons["live.key.\(name)"]
        XCTAssertTrue(key.waitForExistence(timeout: 5), "Touche introuvable : \(name)")
        key.tap()
    }

    /// Validation goes through the service: the check's value changes after the tap (the name stays « Série N »). We wait
    /// until it is exactly « validée » (and not « non validée »).
    @MainActor
    private func waitUntilValidated(_ check: XCUIElement, _ message: String = "Série non validée", timeout: TimeInterval = 10) {
        let validated = NSPredicate(format: "value == %@", "validée")
        let expectation = XCTNSPredicateExpectation(predicate: validated, object: check)
        let state = "\(check.label), \(String(describing: check.value))"
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed, "\(message) : \(state)")
    }

    /// Waits for the element, scrolls it up until it is hittable (at most `maxSwipes` times), then taps it.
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
