import XCTest

/// A program received by link (design of 2026-12-26, §7), through the app's own scheme: the link opens the sheet of the
/// program over the tabs, its two actions are in reach before any scrolling, and « Ajouter sans l'activer » confirms. The
/// universal link (`https://pulserecovery.app/p#…`) needs the associated domain: it is checked by hand on the iPhone.
final class SharedProgramLinkUITests: XCTestCase {
    private static let maxSwipes = 8

    /// « PPL 6 jours », 33 exercises over six days, as the app wrote it on 27 December 2026: about three screens of rows.
    private static let sixDayProgram = """
        fr.seonay.pulse://program#v1.rZTPcuMgDMZfJcMZZhK3zez2GXroPeMDBiWwS8ALpmm303df4X_Bdt30sBcf4IekT_rkdyLJ4-GdWPJInmNQhJJXPDi\
        QCqxQrPYQAqu4r8AYQu_onu629AfdFduSHohQEJoeOnOhtIUEpXv8_GyZGgSTIH7nAMbYPSCxb4nGawF1YDXml-5imeCVmXF0l8iL15hPRG8ypqDFNmOEj6n\
        yPNtIlOUHHbQmPb1Ww1EEHrTJ13QE4A1I5t1lQJgOjuFb8Nws8P6cea4DzKrJtGPv8Ap8J2rWomLEFD-fB0jGczWMI6NGaU9wCldpcFqdTz9E86btiSVwrYZ\
        OkdI145WMotHOritqMXkT69spuDne6lEqDV4bsGE9YjbYoDbFqF9bYdKocjvnDZzMbIC_Y-vWf0x4F4J7Af-JQOWikTi0r-Okxwq4ZMMWXJV-sgZ55mTzr-y\
        ddWFi8DHsVE-rOcS6dn7m8wV75ALaeJMtXJaIdlpa2QMqDt0tg7_p5zLTOHFypkJx_IuEPxHFrJq5t9VtN1fRnLjX3LJQG910cZdL33Ar03r8P5-WtJvQ89N\
        mv_nlok_LekGBWB4tkL6nD9Ric8uPfw
        """

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The person reads the top of a long program: both actions are already there, without scrolling to its end.
    @MainActor
    func testBothActionsOfAReceivedProgramAreInReachBeforeAnyScrolling() throws {
        let app = seededApp()
        app.launch()
        try openTheLinkFromToday(in: app)

        let activate = app.buttons["program.received.activate"]
        let add = app.buttons["program.received.add"]
        XCTAssertTrue(activate.waitForExistence(timeout: 5), "« En faire mon programme » is not in the sheet")
        XCTAssertTrue(add.exists, "« Ajouter sans l'activer » is not in the sheet")
        XCTAssertTrue(activate.isHittable, "« En faire mon programme » is out of reach before any scrolling")
        XCTAssertTrue(add.isHittable, "« Ajouter sans l'activer » is out of reach before any scrolling")
        keepPicture(named: "Received program: the sheet as it opens")
    }

    @MainActor
    func testAddingAReceivedProgramWithoutActivatingItConfirmsThenCloses() throws {
        let app = seededApp()
        app.launch()
        try openTheLinkFromToday(in: app)

        tapWhenHittable(app.buttons["program.received.add"], in: app, timeout: 15)
        let confirmation = element(whoseLabelBeginsWith: "Programme ajouté", in: app)
        XCTAssertTrue(confirmation.waitForExistence(timeout: 10), "No confirmation after « Ajouter sans l'activer »")
        XCTAssertTrue(confirmation.isHittable, "The confirmation is out of sight")
        keepPicture(named: "Received program: added without activating")
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5), "The sheet stays open after « Fermer »")
    }

    /// The link launches the app: its request waits for the tabs (§7.1).
    @MainActor
    func testAProgramLinkThatLaunchesTheAppOpensItsSheet() throws {
        let app = seededApp()
        // The app of an earlier test may still run: the link has to start it.
        app.terminate()
        app.open(try XCTUnwrap(URL(string: Self.sixDayProgram)))

        XCTAssertTrue(app.buttons["program.received.activate"].waitForExistence(timeout: 30),
                      "The link that launched the app did not open the sheet of the program")
        XCTAssertTrue(element(whoseLabelBeginsWith: "PPL 6 jours", in: app).exists,
                      "The sheet does not name the program of the link")
    }

    /// The app of the other UI tests: a store in memory, a finished profile whose program is « PPL 3 jours », a frozen
    /// Monday morning, texts in French.
    @MainActor
    private func seededApp() -> XCUIApplication {
        let app = XCUIApplication()
        // The clock frozen by `-PulseNow` is read with the simulator's time zone: Paris's keeps the same day, whatever
        // the time zone of the Mac running the tests.
        app.launchEnvironment["TZ"] = "Europe/Paris"
        app.launchArguments = [
            "-PulseStore", "inMemory",
            "-PulseSeed", "onboardedPPL",
            "-PulseHealthScenario", "goodNight",
            "-PulseNow", "2026-11-02T07:00:00+01:00",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"
        ]
        return app
    }

    /// Waits for Today, then hands the link to the running app, the way a tap on it does.
    @MainActor
    private func openTheLinkFromToday(in app: XCUIApplication) throws {
        XCTAssertTrue(app.buttons["supplements.card"].waitForExistence(timeout: 15), "Today did not show")
        app.open(try XCTUnwrap(URL(string: Self.sixDayProgram)))
        XCTAssertTrue(element(whoseLabelBeginsWith: "PPL 6 jours", in: app).waitForExistence(timeout: 15),
                      "The sheet does not name the program of the link")
    }

    /// The first element, of any type, whose label begins with `text`: XCTest may file a title under more than one type.
    @MainActor
    private func element(whoseLabelBeginsWith text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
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

    /// Keeps a picture of the screen in the result bundle, which a run of this class alone uploads (`tests-app.yml` with
    /// `-f ui-test=PulseUITests/SharedProgramLinkUITests`): the only look at this sheet that needs no device.
    @MainActor
    private func keepPicture(named name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
