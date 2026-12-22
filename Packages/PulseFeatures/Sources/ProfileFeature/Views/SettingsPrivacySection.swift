import PulseDesignSystem
import SwiftUI

// MARK: - Usage statistics

/// "Share anonymous usage statistics" (docs/analytics.md): on by default, per device, honoured from the next event on. The
/// footer says what is sent, where, for how long, and what never is.
struct UsageStatisticsSection: View {
    nonisolated static let settings: [SettingID] = [.usageStatistics]

    let model: SettingsModel

    var body: some View {
        Section {
            SettingsToggle(title: String(localized: "Partager des statistiques d'usage anonymes", bundle: .module),
                           isOn: Binding(get: { model.usageStatistics }, set: { model.setUsageStatistics($0) }))
                .accessibilityIdentifier(ProfileIdentifiers.usageStatistics)
        } header: {
            Text(String(localized: "Confidentialité", bundle: .module))
        } footer: {
            Text(Self.footerText)
        }
        .listRowBackground(PulsePalette.surface)
    }

    /// What is sent and what never is, under the toggle.
    static var footerText: String {
        String(localized: """
            Pulse compte les écrans ouverts et les fonctions utilisées, sans identifiant, sur son propre serveur en France. \
            Jamais tes données de santé ni ce que tu écris, et rien ne sert à te suivre. Les statistiques sont effacées au \
            bout de 25 mois.
            """, bundle: .module)
    }
}
