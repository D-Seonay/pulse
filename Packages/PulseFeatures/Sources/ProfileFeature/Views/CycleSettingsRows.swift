import PulseDesignSystem
import SwiftUI

/// « Tenir compte de mon cycle » (#243): the switch, an explanation row and, on the Apple Health page, what the periods
/// read say. Nothing without the cycle service. Kept on this iPhone.
struct CycleSettingsRows: View {
    let model: SettingsModel
    let explanation: String
    /// True on the Apple Health page: the row of periods read follows the switch being on.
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
