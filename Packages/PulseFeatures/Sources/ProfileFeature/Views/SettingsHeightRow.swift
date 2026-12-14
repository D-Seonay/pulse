import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La taille du profil. En centimètres, un champ qui s'écrit à la validation ou quand il perd le focus ; dans une région au
/// système américain ou britannique, deux menus, pieds et pouces (issue #195). La taille reste stockée en centimètres.
struct SettingsHeightRow: View {
    let model: SettingsModel
    let heightCm: Double?

    var body: some View {
        let title = String(localized: "Taille", bundle: .module)
        if PulseUnits.current.heightUnit == .feetAndInches {
            AdaptiveRow { isLarge in
                Text(title)
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
                if !isLarge { Spacer(minLength: 8) }
                ImperialHeightPicker(title: title, centimeters: heightCm) { [model] centimeters in
                    Task { await model.commitImperialHeight(centimeters) }
                }
            }
            .frame(minHeight: 44)
        } else {
            SettingsTextField(title: title, spokenTitle: ProfileText.heightFieldLabel,
                              prompt: String(localized: "Facultatif", bundle: .module), stored: Self.height(heightCm),
                              unit: String(localized: "cm", bundle: .module), isNumeric: true) { [model] text in
                await model.commitHeight(text)
                return Self.height(model.profile?.heightCm)
            }
        }
    }

    /// « 178 », « 178,5 » ; vide sans taille.
    static func height(_ centimeters: Double?) -> String {
        centimeters.map { PulseFormat.decimal($0, maxFractionDigits: 1) } ?? ""
    }
}
