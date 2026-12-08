import PulseDesignSystem
import SwiftUI

/// « Tenir compte de mon cycle » (#243) : l'interrupteur, une ligne d'explication et, sur la page Apple Santé, ce que disent les
/// règles lues. Rien sans le service du cycle. Gardé sur cet iPhone.
struct CycleSettingsRows: View {
    let model: SettingsModel
    let explanation: String
    /// Vrai sur la page Apple Santé : la ligne des règles lues suit l'interrupteur allumé.
    var showsReading = true

    var body: some View {
        if let considers = model.considersCycle {
            SettingsToggle(title: CycleSettingsText.title, isOn: Binding(get: { considers }, set: { [model] on in
                Task { await model.setConsidersCycle(on) }
            }))
            .disabled(model.isChangingCycle)
            .accessibilityHint(explanation)
            Text(explanation)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            if showsReading, considers, let reading = model.cycleReading {
                let line = CycleSettingsText.reading(reading, calendar: model.environment.calendar,
                                                     today: model.environment.now())
                Text(line.text)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(line.spoken)
            }
        }
    }
}
