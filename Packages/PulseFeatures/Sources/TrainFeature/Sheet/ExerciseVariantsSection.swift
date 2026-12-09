import PulseContent
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Chaque prise ou variante, ce qu'elle change, et les muscles qu'elle met en avant dans la couleur des muscles principaux.
struct ExerciseVariantsSection: View {
    let variants: [ExerciseVariant]
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        if !variants.isEmpty {
            let accent = MuscleIntensity.color(level: 4, accent: PulsePalette.accent(for: theme).accent)
            VStack(alignment: .leading, spacing: 10) {
                PulseSectionHeader(String(localized: "Prises et variantes", bundle: .module))
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(variants.indices, id: \.self) { index in
                            if index > 0 {
                                Divider().overlay(PulsePalette.line)
                            }
                            row(variants[index], accent: accent)
                        }
                    }
                }
            }
        }
    }

    private func row(_ variant: ExerciseVariant, accent: Color) -> some View {
        let name = variant.name.localized
        let effect = variant.effect.localized
        let emphasis = names(variant.emphasis)
        return VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            Text(effect)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if !emphasis.isEmpty {
                legend(color: accent, text: String(localized: "Accent : \(emphasis)", bundle: .module))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emphasis.isEmpty
            ? "\(name). \(effect)"
            : String(localized: "\(name). \(effect) Accent : \(emphasis).", bundle: .module))
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text(text)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
    }

    private func names(_ muscles: [Muscle]) -> String {
        muscles.map(\.localizedName).joined(separator: ", ")
    }
}
