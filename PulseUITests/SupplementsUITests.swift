import XCTest

/// Spec M5 §12 : créer un complément depuis l'accueil, puis le cocher. L'action « Pris » de la notification réelle se vérifie
/// à la main sur l'iPhone.
final class SupplementsUITests: XCTestCase {
    private static let maxSwipes = 6

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateASupplementThenTakeIt() {
        let app = XCUIApplication()
        // L'horloge figée par `-PulseNow` est lue avec le fuseau du simulateur : celui de Paris garde le même jour, quel que
        // soit le fuseau du Mac qui lance les tests (Xcode Cloud compris).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T07:00:00+01:00",
            // Textes en français, quelle que soit la langue du simulateur (les catalogues ont aussi l'anglais, #95).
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

        // Créatine à 8:00, et il est 7:00 : c'est la prochaine prise.
        // La coche est un interrupteur (nom = le complément, valeur « Pris » / « Pas pris ») : XCTest peut la ranger sous
        // `button` ou `switch`, on interroge donc `.any`.
        let check = app.descendants(matching: .any).matching(identifier: "supplements.check.Créatine").firstMatch
        tapWhenHittable(check, in: app, timeout: 10)
        let summary = app.descendants(matching: .any).matching(identifier: "supplements.summary").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "label CONTAINS %@", "sur 1 pris")
        expectation(for: predicate, evaluatedWith: summary)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(summary.label.hasPrefix("1"), "Prise non comptée : \(summary.label)")
    }

    /// #181 : la pastille « Collagène », la dernière de la rangée, préremplit le nom ; la dose reste à saisir.
    @MainActor
    func testCollagenPillFillsTheForm() {
        let app = XCUIApplication()
        // L'horloge figée par `-PulseNow` est lue avec le fuseau du simulateur : celui de Paris garde le même jour, quel que
        // soit le fuseau du Mac qui lance les tests (Xcode Cloud compris).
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
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "Pastille « Collagène » introuvable")
        // La rangée des pastilles défile à l'horizontale : on la fait glisser jusqu'à la dernière.
        let row = app.scrollViews.containing(.button, identifier: "Collagène").firstMatch
        var swipes = 0
        while !pill.isHittable, swipes < Self.maxSwipes {
            row.swipeLeft()
            swipes += 1
        }
        pill.tap()

        XCTAssertEqual(app.textFields["supplements.form.name"].value as? String, "Collagène")
        XCTAssertFalse(app.buttons["supplements.form.save"].isEnabled, "Sans dose, « Enregistrer » reste inactif")
    }

    /// #182 : sans poids, « Dose selon mon poids » est grisé ; une pesée ajoutée depuis le formulaire l'active, et le ratio saisi
    /// donne la dose calculée (75 kg × 0,1 g/kg = 7,5 g).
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
        XCTAssertFalse(perKg.isEnabled, "Sans poids, la dose selon le poids reste grisée")
        tapWhenHittable(app.buttons["supplements.form.addWeight"], in: app)
        let weight = app.textFields["supplements.weighIn.field"]
        tapWhenHittable(weight, in: app)
        weight.typeText("75")
        tapWhenHittable(app.buttons["supplements.weighIn.save"], in: app)

        XCTAssertTrue(perKg.waitForExistence(timeout: 5))
        let enabled = NSPredicate(format: "isEnabled == true")
        expectation(for: enabled, evaluatedWith: perKg)
        waitForExpectations(timeout: 5)
        // Un interrupteur de formulaire se touche par son bouton, à droite de la ligne.
        perKg.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let ratio = app.textFields["supplements.form.ratio"]
        tapWhenHittable(ratio, in: app)
        ratio.typeText("0,1")

        let preview = app.descendants(matching: .any).matching(identifier: "supplements.form.preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "Aperçu du calcul introuvable")
        XCTAssertTrue(preview.label.contains("7,5"), "Dose calculée inattendue : \(preview.label)")
        tapWhenHittable(app.buttons["supplements.form.save"], in: app)
        let check = app.descendants(matching: .any).matching(identifier: "supplements.check.Créatine").firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 10))
    }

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
