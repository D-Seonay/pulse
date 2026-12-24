import XCTest

/// The English version (#95): the app launched in English, United States region, goes through the five tabs and fails if a displayed
/// text looks French (French accented letters, « » quotes, common French words). The starting data is
/// that of a profile that finished onboarding (`-PulseSeed onboardedPPL`): the program and exercises come from the bundled
/// content, also in English. Only the proper names in `allowed` are dropped. The maintainer runs it.
final class EnglishLocalizationUITests: XCTestCase {
    private static let maxSwipes = 6
    /// The tabs, in tab bar order, with an identifier specific to each screen.
    private static let tabs: [(name: String, screen: String)] = [
        ("Today", "today.score"),
        ("Train", "train.free"),
        ("Planning", "planning.today"),
        ("Stats", "stats.screen"),
        ("Profile", "profile.screen")
    ]
    /// The letters and signs specific to French.
    private static let frenchCharacters = CharacterSet(charactersIn: "éèêëàâçùûôîïœÉÈÊÀÇ«»")
    /// Common French words that an English text does not contain.
    private static let frenchWords: Set<String> = [
        "le", "la", "les", "des", "du", "une", "et", "avec", "sur", "ton", "ta", "tes", "votre", "aujourd", "séance", "seance",
        "séances", "semaine", "jour", "jours", "repos", "série", "séries", "aucun", "aucune", "pas"
    ]
    /// Proper names, written the same in both languages.
    private static let allowed: Set<String> = ["Pulse"]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testNoFrenchTextInEnglish() {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: New York's, matching the United States
        // region and the offset of `-PulseNow`, keeps Monday 08:00 whatever the Mac's time zone (Xcode Cloud included).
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
            XCTAssertTrue(button.waitForExistence(timeout: 15), "English tab not found: \(tab.name)")
            guard button.exists else { continue }
            button.tap()
            _ = app.descendants(matching: .any)[tab.screen].waitForExistence(timeout: 10)
            var seen: Set<String> = []
            for swipe in 0...Self.maxSwipes {
                for label in visibleTexts(in: app) where seen.insert(label).inserted {
                    XCTAssertFalse(looksFrench(label), "French text in the \(tab.name) tab: « \(label) »")
                }
                guard swipe < Self.maxSwipes else { break }
                app.swipeUp()
            }
        }
    }

    // MARK: Helpers

    /// The labels of the texts and buttons on screen.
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
