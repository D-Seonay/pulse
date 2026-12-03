import PulseDesignSystem
import SwiftUI

/// « Apple Watch » : visible seulement avec une montre jumelée. L'état de l'installation, puis l'interrupteur qui ouvre Pulse sur la
/// montre au début d'une séance (spec V2c §4.1). Distincte de « Je n'ai pas de montre » (Apple Santé), qui ne touche que la bannière
/// du check-in.
struct WatchSettingsSection: View {
    let model: SettingsModel

    var body: some View {
        if let installText = model.watchInstallText {
            Section {
                Label {
                    Text(installText)
                        .foregroundStyle(PulsePalette.text)
                } icon: {
                    Image(systemName: model.watchInstall == .installed ? "checkmark.circle" : "applewatch")
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
                SettingsToggle(title: String(localized: "Ouvrir Pulse sur la montre au début d'une séance", bundle: .module),
                               isOn: Binding(get: { model.opensWatchAppOnStart },
                                             set: { model.setOpensWatchAppOnStart($0) }))
                    .accessibilityIdentifier(ProfileIdentifiers.watchOpensOnStart)
            } header: {
                Text(String(localized: "Apple Watch", bundle: .module))
            } footer: {
                Text(String(localized: """
                    Quand tu lances une séance sur l'iPhone, la montre ouvre Pulse pour te montrer la série et le repos. \
                    Tu peux aussi l'ouvrir à la main.
                    """, bundle: .module))
            }
            .listRowBackground(PulsePalette.surface)
        }
    }
}
