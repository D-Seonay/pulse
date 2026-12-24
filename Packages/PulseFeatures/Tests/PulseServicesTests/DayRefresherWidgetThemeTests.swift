import Foundation
import PulseDomain
import PulseServices
import Testing

/// The widgets' mood and appearance follow the profile on each day refresh: those chosen before this version reach the widgets
/// without touching the setting again.
struct DayRefresherWidgetThemeTests {
    @Test func refreshSharesTheProfileThemeWithTheWidgets() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        try await fixture.adopt()
        var profile = try #require(try await fixture.profiles.load())
        profile.theme = .amethyst
        profile.appearance = .system
        try await fixture.profiles.save(profile)

        _ = await fixture.refresher.refresh(origin: .foreground)

        #expect(await fixture.widgets.publishedThemes == [.amethyst])
        #expect(await fixture.widgets.publishedAppearances == [.system])
    }

    @Test func withoutAProfileNoThemeIsShared() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        _ = await fixture.refresher.refresh(origin: .foreground)
        #expect(await fixture.widgets.publishedThemes.isEmpty)
        #expect(await fixture.widgets.publishedAppearances.isEmpty)
    }
}
