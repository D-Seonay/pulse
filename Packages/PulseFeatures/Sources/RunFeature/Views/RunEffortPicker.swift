import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Le RPE global de la course, de 1 à 10, ou « Pas évalué » (spec V2a §4.5, §5.2). Aucune valeur n'est présélectionnée : tant
/// que rien n'est touché, aucune pastille n'est allumée, pas même « Pas évalué ». La même échelle que l'effort d'une séance et
/// le RPE d'une série (`ScalePills` à 56 pt) : cinq colonnes, trois aux tailles d'accessibilité, puis « Pas évalué » sur
/// toute la largeur.
struct RunEffortPicker: View {
    @Binding var selection: Int?
    /// « Pas évalué » a été choisi : la pastille s'allume, la valeur reste `nil`.
    @State private var choseUnset = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Une case de l'échelle : une note de 1 à 10, ou « Pas évalué ».
    enum Choice: Hashable {
        case value(Int)
        case unset
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Effort global ressenti", bundle: .module))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(Self.prompt)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            ScalePills(options: Self.valueOptions, selection: choice, height: PulseMetrics.minButtonHeight,
                       columns: typeSize.isAccessibilitySize ? 3 : 5)
            ScalePills(options: [Self.unsetOption], selection: choice, height: PulseMetrics.minButtonHeight)
        }
        .accessibilityElement(children: .contain)
    }

    /// La case allumée : la note choisie, « Pas évalué » s'il a été touché, sinon aucune.
    private var choice: Binding<Choice?> {
        Binding(get: {
            if let selection { return .value(selection) }
            return choseUnset ? .unset : nil
        }, set: { newValue in
            switch newValue {
            case .value(let value)?:
                selection = value
                choseUnset = false
            case .unset?:
                selection = nil
                choseUnset = true
            case nil:
                break
            }
        })
    }

    /// « Évalue ton effort : sinon, Pulse l'estime ». « Note » désigne seulement le texte libre du récap.
    static var prompt: String {
        String(localized: "Évalue ton effort : sinon, Pulse l'estime", bundle: .module)
    }

    /// « 7 sur 10 ».
    static func spoken(_ value: Int) -> String {
        PulseSpoken.outOf(value, RunRecapModel.rpeRange.upperBound)
    }

    /// Les dix notes, chacune avec l'identifiant que les tests d'interface touchent (`run.recap.rpe.7`).
    static var valueOptions: [ScalePills<Choice>.Option] {
        RunRecapModel.rpeRange.map { value in
            ScalePills.Option(value: .value(value), label: "\(value)", spokenLabel: Self.spoken(value),
                              identifier: RunIdentifiers.effortPrefix + "\(value)")
        }
    }

    /// « Pas évalué », seul sur sa ligne : son texte ne tiendrait pas dans une case de note.
    static var unsetOption: ScalePills<Choice>.Option {
        let label = String(localized: "Pas évalué", bundle: .module)
        return ScalePills.Option(value: .unset, label: label, spokenLabel: label, identifier: RunIdentifiers.effortUnset)
    }
}
