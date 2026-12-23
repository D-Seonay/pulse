import XCTest

/// L'audit d'accessibilité automatique d'Xcode (`performAccessibilityAudit`) sur chaque écran principal : les cinq onglets, la
/// séance en direct et son récap. Il complète la vérification à la main (`docs/app-store/verification-accessibilite.md`) : il
/// attrape les libellés manquants, les cibles trop petites, les textes coupés et les contrastes, pas l'ordre de lecture ni
/// la qualité des phrases dites. C'est Mathéo qui le lance.
final class AccessibilityAuditUITests: XCTestCase {
    private static let maxSwipes = 6

    /// The findings still to fix (#356), counted per screen and per kind: one more fails the test. Lower a count with its fix.
    private static let knownFindings = [
        "Aujourd'hui: Dynamic Type font sizes are unsupported": 1,
        "Aujourd'hui: Potentially inaccessible text": 1,
        "Séance: Text clipped": 3,
        "Stats: Text clipped": 2,
        "Profil: Text clipped": 1,
        "Séance en direct: Hit area is too small": 4
    ]

    /// What the audits found on all screens, one line per finding, grouped by screen and kind (the keys of `knownFindings`).
    @MainActor private var findings: [String: [String]] = [:]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryMainScreenPassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        // L'horloge figée par `-PulseNow` est lue avec le fuseau du simulateur : celui de Paris garde le même jour, quel que
        // soit le fuseau du Mac qui lance les tests (Xcode Cloud compris).
        app.launchEnvironment["TZ"] = "Europe/Paris"
        // Mêmes arguments que `OnboardingFlowUITests` : magasin en mémoire, Santé simulée (nuit « goodNight »), horloge figée
        // au lundi 2 novembre 2026.
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T08:00:00+01:00",
            // Textes en français, quelle que soit la langue du simulateur (les catalogues ont aussi l'anglais, #95).
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        app.launch()

        completeOnboarding(in: app)

        // Aujourd'hui : le cadran du score est affiché une fois l'onboarding terminé.
        XCTAssertTrue(app.staticTexts["today.score"].waitForExistence(timeout: 15))
        try audit(app, screen: "Aujourd'hui")

        // Séance (l'onglet qui entraîne) : l'entrée « Séance libre » sert aussi plus bas.
        openTab("Séance", in: app)
        XCTAssertTrue(app.buttons["train.free"].waitForExistence(timeout: 10))
        try audit(app, screen: "Séance")

        openTab("Planning", in: app)
        XCTAssertTrue(app.buttons["planning.today.start"].waitForExistence(timeout: 10)
            || app.descendants(matching: .any)["planning.today"].waitForExistence(timeout: 10))
        try audit(app, screen: "Planning")

        openTab("Stats", in: app)
        // Le titre de l'onglet (`stats.screen`) : il n'existe que sur Stats, contrairement à un défilement du Planning encore là.
        XCTAssertTrue(app.descendants(matching: .any)["stats.screen"].waitForExistence(timeout: 10))
        try audit(app, screen: "Stats")

        openTab("Profil", in: app)
        // L'en-tête du profil (`profile.screen`) : propre à l'onglet Profil.
        XCTAssertTrue(app.descendants(matching: .any)["profile.screen"].waitForExistence(timeout: 10))
        try audit(app, screen: "Profil")

        // The planned session: the live screen, then the recap. The recap needs a validated set: without one, « Terminer »
        // offers to give the session up instead (#205).
        openTab("Aujourd'hui", in: app)
        tapWhenHittable(app.buttons["today.session.start"], in: app, timeout: 15)
        XCTAssertTrue(app.buttons["live.finish"].waitForExistence(timeout: 15))
        try audit(app, screen: "Séance en direct")
        validateFirstSet(in: app)
        tapWhenHittable(app.buttons["live.finish"], in: app)
        tapWhenHittable(app.buttons["Terminer quand même"], in: app)
        XCTAssertTrue(app.buttons["recap.later"].waitForExistence(timeout: 15))
        try audit(app, screen: "Récap de séance")
        continueAfterFailure = true

        for (kind, lines) in findings.sorted(by: { $0.key < $1.key }) {
            let known = Self.knownFindings[kind, default: 0]
            XCTAssertLessThanOrEqual(lines.count, known, "\(kind), \(known) known:\n" + lines.joined(separator: "\n"))
        }
    }

    // MARK: Parcours

    @MainActor
    private func completeOnboarding(in app: XCUIApplication) {
        // Le contenu de bienvenue n'apparaît qu'une fois le modèle démarré : on attend le bouton.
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

    /// Touche l'onglet par son nom (la barre d'onglets se replie au défilement : `tapWhenHittable` la fait réapparaître).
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
    /// stopping at the first one would cost a full run per finding.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        try XCTContext.runActivity(named: "Accessibility audit: \(screen)") { _ in
            try app.performAccessibilityAudit { issue in
                let name = issue.element.map { "\"\($0.label)\" [\($0.identifier)] \($0.frame)" } ?? "no element"
                let kind = "\(screen): \(issue.compactDescription)"
                // Printed at once: a later step that fails does not lose them.
                print("Accessibility finding: \(kind): \(name)")
                // Two kinds are reported without failing the test: contrast, which the audit also flags on white over the
                // black button (`PaletteTests` computes the real ratios), and « partially unsupported » text sizes, flagged
                // on labels that use a text style.
                if issue.auditType != .contrast, !issue.compactDescription.contains("partially unsupported") {
                    self.findings[kind, default: []].append(name)
                }
                return true
            }
        }
    }

    // MARK: Aide

    /// Attend l'élément, puis glisse le doigt vers le haut (`swipeUp`, qui montre le contenu plus bas) tant qu'il n'est pas
    /// touchable, au plus `maxSwipes` fois, avant de le toucher.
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
