import Foundation
@testable import ProfileFeature
import PulseDesignSystem
import PulseDomain
import Testing

/// The Light, Dark or System appearance in the Display section of Settings (issue #185).
extension SettingsModelTests {
    /// The chosen appearance is saved and goes right away to the app, which applies it without a relaunch (issue #185).
    @Test func appearanceUpdateIsSavedAndReachesTheApp() async throws {
        _ = try await storeProfile()
        let saved = SavedProfiles()
        let model = SettingsModel(environment: environment()) { saved.profiles.append($0) }
        await model.load()
        #expect(model.profile?.appearance == .light, "A profile from before the setting stays on paper")

        await model.update { $0.appearance = .dark }
        await model.update { $0.appearance = .system }

        #expect(try await profiles.load()?.appearance == .system)
        #expect(saved.profiles.map(\.appearance) == [.dark, .system])
    }

    @Test func appearancePillsReadLightDarkThenSystem() {
        #expect(DisplaySettingsSection.appearanceOrder == [.light, .dark, .system])
        #expect(DisplaySettingsSection.appearanceOrder.map(\.title) == ["Clair", "Sombre", "Système"])
    }
}
