import XCTest

/// La version anglaise (#95) : l'app lancée en anglais, région États-Unis, parcourt les cinq onglets et échoue si un texte affiché
/// a l'air français (lettres accentuées du français, guillemets « », mots courants du français). Les données de départ sont
/// celles d'un profil qui a terminé l'onboarding (`-PulseSeed onboardedPPL`) : le programme et les exercices viennent du contenu
/// embarqué, lui aussi en anglais. Seuls les noms propres de `allowed` sont écartés. C'est Mathéo qui le lance.
final class EnglishLocalizationUITests: XCTestCase {
    private static let maxSwipes = 6
    /// Les onglets, dans l'ordre de la barre, avec un identifiant propre à chaque écran.
    private static let tabs: [(name: String, screen: String)] = [
        ("Today", "today.score"),
        ("Train", "train.free"),
        ("Planning", "planning.today"),
        ("Stats", "stats.screen"),
        ("Profile", "profile.screen")
    ]
    /// Les lettres et signes propres au français.
    private static let frenchCharacters = CharacterSet(charactersIn: "éèêëàâçùûôîïœÉÈÊÀÇ«»")
    /// Des mots courants du français qu'un texte anglais ne contient pas.
    private static let frenchWords: Set<String> = [
        "le", "la", "les", "des", "du", "une", "et", "avec", "sur", "ton", "ta", "tes", "votre", "aujourd", "séance", "seance",
        "séances", "semaine", "jour", "jours", "repos", "série", "séries", "aucun", "aucune", "pas"
    ]
    /// Des noms propres, écrits pareil dans les deux langues.
    private static let allowed: Set<String> = ["Pulse"]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testNoFrenchTextInEnglish() {
        let app = XCUIApplication()
        // L'horloge figée par `-PulseNow` est lue avec le fuseau du simulateur : celui de New York, accordé à la région
        // États-Unis et au décalage de `-PulseNow`, garde le lundi 8 h quel que soit le fuseau du Mac (Xcode Cloud compris).
        app.launchEnvironment["TZ"] = "America/New_York"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T08:00:00-05:00",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()

        for tab in Self.tabs {
            let button = app.tabBars.buttons[tab.name]
            // Scrolling down folds the tab bar into its selected tab: scrolling back up unfolds it.
            for _ in 0..<Self.maxSwipes where !button.exists { app.swipeDown() }
            XCTAssertTrue(button.waitForExistence(timeout: 15), "Onglet anglais introuvable : \(tab.name)")
            guard button.exists else { continue }
            button.tap()
            _ = app.descendants(matching: .any)[tab.screen].waitForExistence(timeout: 10)
            var seen: Set<String> = []
            for swipe in 0...Self.maxSwipes {
                for label in visibleTexts(in: app) where seen.insert(label).inserted {
                    XCTAssertFalse(looksFrench(label), "Texte français dans l'onglet \(tab.name) : « \(label) »")
                }
                guard swipe < Self.maxSwipes else { break }
                app.swipeUp()
            }
        }
    }

    // MARK: Aide

    /// Les libellés des textes et des boutons à l'écran.
    @MainActor
    private func visibleTexts(in app: XCUIApplication) -> [String] {
        let elements = app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex
        return elements.compactMap { element in
            guard element.exists else { return nil }
            let label = element.label.trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? nil : label
        }
    }

    private func looksFrench(_ text: String) -> Bool {
        let cleaned = Self.allowed.reduce(text) { $0.replacingOccurrences(of: $1, with: "") }
        if cleaned.unicodeScalars.contains(where: Self.frenchCharacters.contains) { return true }
        let words = cleaned.lowercased().split { !$0.isLetter }.map(String.init)
        return words.contains { Self.frenchWords.contains($0) }
    }
}
