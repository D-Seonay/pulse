import XCTest

/// M5 spec §12: create a supplement from Today, then check it. The « Pris » action of the real notification is verified
/// by hand on the iPhone.
final class SupplementsUITests: XCTestCase {
    private static let maxSwipes = 6

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateASupplementThenTakeIt() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T07:00:00+01:00",
            // Texts in French, whatever the simulator's language (the catalogs also have English, #95).
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        tapWhenHittable(app.buttons["supplements.card"], in: app, timeout: 15)
        tapWhenHittable(app.buttons["supplements.add"], in: app)
        tapWhenHittable(app.buttons["Créatine"], in: app)
        let dose = app.textFields["supplements.form.dose"]
        tapWhenHittable(dose, in: app)
        dose.typeText("5")
        tapWhenHittable(app.buttons["supplements.form.save"], in: app)

        // Creatine at 08:00, and it is 07:00: it is the next intake.
        // The check is a switch (name = the supplement, value « Pris » / « Pas pris »): XCTest may file it under
        // `button` or `switch`, so we query `.any`.
        let check = app.descendants(matching: .any).matching(identifier: "supplements.check.Créatine").firstMatch
        tapWhenHittable(check, in: app, timeout: 10)
        let summary = app.descendants(matching: .any).matching(identifier: "supplements.summary").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "label CONTAINS %@", "sur 1 pris")
        expectation(for: predicate, evaluatedWith: summary)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(summary.label.hasPrefix("1"), "Intake not counted: \(summary.label)")
    }

    /// #181: the « Collagène » chip, the last of the row, prefills the name; the dose is still to be entered.
    @MainActor
    func testCollagenPillFillsTheForm() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests (Xcode Cloud included).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T07:00:00+01:00",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        tapWhenHittable(app.buttons["supplements.card"], in: app, timeout: 15)
        tapWhenHittable(app.buttons["supplements.add"], in: app)
        let pill = app.buttons["Collagène"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "« Collagène » pill not found")
        // The chip row scrolls horizontally: we drag it to the last one.
        let row = app.scrollViews.containing(.button, identifier: "Collagène").firstMatch
        var swipes = 0
        while !pill.isHittable, swipes < Self.maxSwipes {
            row.swipeLeft()
            swipes += 1
        }
        pill.tap()

        XCTAssertEqual(app.textFields["supplements.form.name"].value as? String, "Collagène")
        XCTAssertFalse(app.buttons["supplements.form.save"].isEnabled, "Without a dose, « Enregistrer » stays disabled")
    }

    /// #182: without a weight, « Dose selon mon poids » is grayed out; a weigh-in added from the form enables it, and the ratio
    /// entered gives the computed dose (75 kg × 0.1 g/kg = 7.5 g).
    @MainActor
    func testPerKgDoseNeedsAWeighInThenComputesTheDose() {
        let app = XCUIApplication()
        app.launchEnvironment["TZ"] = "Europe/Paris"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T07:00:00+01:00",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        tapWhenHittable(app.buttons["supplements.card"], in: app, timeout: 15)
        tapWhenHittable(app.buttons["supplements.add"], in: app)
        let name = app.textFields["supplements.form.name"]
        tapWhenHittable(name, in: app)
        // Return closes the keyboard. Left open, it covers « Ajouter mon poids », and one swipe then scrolls the form by more
        // than the part still visible: the button goes from under the keyboard to above the title bar without ever showing.
        name.typeText("Créatine\n")

        let perKg = app.switches["supplements.form.perKg"]
        XCTAssertTrue(perKg.waitForExistence(timeout: 5))
        XCTAssertFalse(perKg.isEnabled, "Without a weight, the weight-based dose stays grayed out")
        tapWhenHittable(app.buttons["supplements.form.addWeight"], in: app)
        let weight = app.textFields["supplements.weighIn.field"]
        tapWhenHittable(weight, in: app)
        weight.typeText("75")
        tapWhenHittable(app.buttons["supplements.weighIn.save"], in: app)

        XCTAssertTrue(perKg.waitForExistence(timeout: 5))
        let enabled = NSPredicate(format: "isEnabled == true")
        expectation(for: enabled, evaluatedWith: perKg)
        waitForExpectations(timeout: 5)
        // A form switch is tapped by its button, on the right of the row.
        perKg.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let ratio = app.textFields["supplements.form.ratio"]
        tapWhenHittable(ratio, in: app)
        ratio.typeText("0,1")

        let preview = app.descendants(matching: .any).matching(identifier: "supplements.form.preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "Calculation preview not found")
        XCTAssertTrue(preview.label.contains("7,5"), "Unexpected computed dose: \(preview.label)")
        tapWhenHittable(app.buttons["supplements.form.save"], in: app)
        let check = app.descendants(matching: .any).matching(identifier: "supplements.check.Créatine").firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 10))
    }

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
