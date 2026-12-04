import Foundation
@testable import ProfileFeature
import PulseDesignSystem
import PulseDomain
import Testing

/// L'apparence Clair, Sombre ou Système dans la section Affichage des Paramètres (issue #185).
extension SettingsModelTests {
    /// L'apparence choisie s'enregistre et part tout de suite vers l'app, qui l'applique sans relance (issue #185).
    @Test func appearanceUpdateIsSavedAndReachesTheApp() async throws {
        _ = try await storeProfile()
        let saved = SavedProfiles()
        let model = SettingsModel(environment: environment()) { saved.profiles.append($0) }
        await model.load()
        #expect(model.profile?.appearance == .light, "Un profil d'avant le réglage reste sur papier")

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
