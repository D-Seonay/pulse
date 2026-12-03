import XCTest

/// Les écrans de l'app montre avec le mode de démonstration (`WatchDemo`, Debug seulement) : le modèle parle aux doublures de
/// `PulseWatchLink` au lieu de l'iPhone et de HealthKit. L'écran d'attente sans séance, puis la série 2 à faire et, après
/// « Valider », le repos. C'est Mathéo qui les lance, sur un simulateur Apple Watch (schéma PulseWatch).
final class WatchSessionUITests: XCTestCase {
    /// Recopiés de `WatchAccessibilityID` (`PulseWatch/Views/WatchStyle.swift`) : la cible de tests ne voit pas le code de l'app.
    private enum Identifier {
        static let idle = "watch.idle"
        static let setHeader = "watch.set.header"
        static let validate = "watch.set.validate"
        static let restTimer = "watch.rest.timer"
        static let skip = "watch.rest.skip"
    }

    /// Textes en français, quelle que soit la langue du simulateur (le catalogue a aussi l'anglais).
    private static let french = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testIdleScreenSaysThereIsNoSession() {
        let app = XCUIApplication()
        app.launchArguments = ["-PulseWatchDemo", "idle"] + Self.french
        app.launch()

        let idle = app.descendants(matching: .any)[Identifier.idle]
        XCTAssertTrue(idle.waitForExistence(timeout: 15))
        XCTAssertTrue(idle.label.contains("Aucune séance en cours"), idle.label)
        XCTAssertTrue(idle.label.contains("Démarre ta séance sur l'iPhone"), idle.label)
    }

    @MainActor
    func testValidatingTheSetShowsTheRest() {
        let app = XCUIApplication()
        app.launchArguments = ["-PulseWatchDemo", "set"] + Self.french
        app.launch()

        // La série 2 : VoiceOver lit l'exercice, la série et ses valeurs d'un seul tenant.
        let header = app.descendants(matching: .any)[Identifier.setHeader]
        XCTAssertTrue(header.waitForExistence(timeout: 15))
        XCTAssertEqual(header.label, "Développé couché, série 2 sur 4, 70 kilos, 5 répétitions")

        let validate = app.buttons[Identifier.validate]
        XCTAssertTrue(validate.waitForExistence(timeout: 5))
        XCTAssertEqual(validate.label, "Valider la série 2")
        // Actif une fois le lien simulé joignable.
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: validate)], timeout: 10)
        validate.tap()

        // L'iPhone simulé répond par le repos : temps restant, « Passer ».
        let rest = app.descendants(matching: .any)[Identifier.restTimer]
        XCTAssertTrue(rest.waitForExistence(timeout: 10))
        XCTAssertTrue(rest.label.hasPrefix("Repos"), rest.label)
        XCTAssertTrue(app.buttons[Identifier.skip].exists)
    }
}
