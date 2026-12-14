import SwiftUI

/// Les interrupteurs de l'app : en clair, la teinte reçue (l'encre ou l'accent, presque noirs) ; en sombre, la piste allumée
/// passe au gris moyen `switchOnRGBA`, car l'accent et l'encre y sont presque blancs et le bouton blanc d'iOS s'y perdrait.
/// Posé à la racine, il vaut pour tous les `Toggle`, y compris ceux qui portent leur propre `.tint`.
public struct PulseSwitchToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PulseSwitch(configuration: configuration)
    }
}

private struct PulseSwitch: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            Toggle(configuration)
                .toggleStyle(.switch)
                .tint(Color(PulsePalette.switchOnRGBA))
        } else {
            Toggle(configuration)
                .toggleStyle(.switch)
        }
    }
}
