@testable import ProfileFeature
import PulseServices
import Testing

// "Share anonymous usage statistics": a per-device setting, on by default, written to its store at once.
extension SettingsModelTests {
    @Test func usageStatisticsAreOnByDefault() async throws {
        _ = try await storeProfile()
        let model = SettingsModel(environment: environment()) { _ in }
        await model.load()
        #expect(model.usageStatistics)
    }

    @Test func usageStatisticsToggleWritesThePreference() async throws {
        _ = try await storeProfile()
        let store = InMemoryAnalyticsPreferencesStore(isEnabled: true)
        var environment = environment()
        environment.analyticsPreferences = store
        let model = SettingsModel(environment: environment) { _ in }
        await model.load()

        model.setUsageStatistics(false)
        #expect(!model.usageStatistics && !store.isEnabled)

        // A new Settings screen reads the choice back.
        let reopened = SettingsModel(environment: environment) { _ in }
        await reopened.load()
        #expect(!reopened.usageStatistics)
    }

    @Test func theUsageStatisticsSettingIsOnTheAboutPage() {
        #expect(SettingsPage.page(of: .usageStatistics) == .about)
        #expect(UsageStatisticsSection.footerText.contains("25 mois"))
    }
}
