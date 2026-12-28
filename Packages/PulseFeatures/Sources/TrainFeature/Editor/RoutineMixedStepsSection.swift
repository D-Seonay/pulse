import PulseDesignSystem
import SwiftUI

/// The steps of a mixed day in the routine editor, read-only: round, exercise, target and load. A mixed day comes from the
/// Hyrox program and is not built here; its loads are changed on the start screen of the session.
struct RoutineMixedStepsSection: View {
    let model: RoutineEditorModel

    var body: some View {
        Section {
            ForEach(model.mixedSteps) { step in
                if model.mixedShowsRounds, step.isFirstOfRound {
                    Text(String(localized: "Tour \(step.round)", bundle: .module))
                        .pulseEyebrow()
                        .accessibilityAddTraits(.isHeader)
                }
                HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
                    Text(step.name)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(step.detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(PulsePalette.text2)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(String(localized: "Étapes", bundle: .module))
        } footer: {
            Text(String(localized: "Les étapes viennent du programme. Les charges se changent sur l'écran de démarrage de la séance.",
                        bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}
