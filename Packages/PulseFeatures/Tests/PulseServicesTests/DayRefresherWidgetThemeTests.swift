import Foundation
import PulseDomain
import PulseServices
import Testing

/// L'ambiance et l'apparence des widgets suivent le profil à chaque passage du jour : celles choisies avant cette version
/// arrivent aux widgets sans retoucher le réglage.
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
