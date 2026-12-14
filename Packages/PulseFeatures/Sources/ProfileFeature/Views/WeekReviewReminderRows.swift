import PulseDesignSystem
import PulseServices
import SwiftUI

/// Le rappel du bilan de la semaine dans les notifications : l'interrupteur, puis l'heure du dimanche. Le réglage est gardé sur
/// cet iPhone.
struct WeekReviewReminderRows: View {
    let model: SettingsModel
    let settings: WeekReviewReminderSettings

    var body: some View {
        SettingsToggle(title: String(localized: "Bilan de la semaine", bundle: .module), isOn: Binding(
            get: { settings.enabled },
            set: { enabled in Task { await model.setWeekReviewReminderEnabled(enabled) } }))
        if settings.enabled {
            Picker(selection: Binding(
                get: { settings.minutes },
                set: { minutes in Task { await model.setWeekReviewReminderMinutes(minutes) } })) {
                ForEach(Self.choices(including: settings.minutes), id: \.self) { Text(SleepPlan.clockText(minutes: $0)).tag($0) }
            } label: {
                Text(String(localized: "Le dimanche à", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .pickerStyle(.menu)
            .tint(PulsePalette.text2)
            .accessibilityValue(ProfileText.clockSpoken(minutes: settings.minutes))
            .frame(minHeight: 44)
        }
        Text(String(localized: "Le dimanche soir, une notification ouvre le bilan de ta semaine : séances, sommeil, records.",
                    bundle: .module))
            .font(.footnote)
            .foregroundStyle(PulsePalette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Les heures proposées, avec l'heure enregistrée si elle n'en fait pas partie : le menu montre toujours la valeur en cours.
    static func choices(including minutes: Int) -> [Int] {
        let choices = WeekReviewReminderSettings.choices
        return choices.contains(minutes) ? choices : (choices + [minutes]).sorted()
    }
}
