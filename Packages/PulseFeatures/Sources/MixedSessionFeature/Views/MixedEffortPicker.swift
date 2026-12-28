import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The overall RPE of the session, from 1 to 10, or « Pas évalué »: the run recap's picker (`RunEffortPicker`, RunFeature,
/// not importable here) on the same `ScalePills`. No value is preselected; five columns, three at accessibility sizes, then
/// « Pas évalué » across the full width.
struct MixedEffortPicker: View {
    @Binding var selection: Int?
    /// « Pas évalué » was chosen: the pill lights up, the value stays `nil`.
    @State private var choseUnset = false
    @Environment(\.dynamicTypeSize) private var typeSize

    enum Choice: Hashable {
        case value(Int)
        case unset
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Effort global ressenti", bundle: .module))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(String(localized: "Évalue ton effort : sinon, Pulse l'estime", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            ScalePills(options: Self.valueOptions, selection: choice, height: PulseMetrics.minButtonHeight,
                       columns: typeSize.isAccessibilitySize ? 3 : 5)
            ScalePills(options: [Self.unsetOption], selection: choice, height: PulseMetrics.minButtonHeight)
        }
        .accessibilityElement(children: .contain)
    }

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

    private static var valueOptions: [ScalePills<Choice>.Option] {
        MixedRecapModel.rpeRange.map { value in
            ScalePills.Option(value: .value(value), label: "\(value)",
                              spokenLabel: PulseSpoken.outOf(value, MixedRecapModel.rpeRange.upperBound),
                              identifier: MixedIdentifiers.effortPrefix + "\(value)")
        }
    }

    private static var unsetOption: ScalePills<Choice>.Option {
        let label = String(localized: "Pas évalué", bundle: .module)
        return ScalePills.Option(value: .unset, label: label, spokenLabel: label, identifier: MixedIdentifiers.effortUnset)
    }
}
