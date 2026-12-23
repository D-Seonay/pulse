import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The overall RPE of the run, from 1 to 10, or « Pas évalué » (spec V2a §4.5, §5.2). No value is preselected: as long
/// as nothing is touched, no pill is lit, not even « Pas évalué ». The same scale as the effort of a session and
/// the RPE of a set (`ScalePills` at 56 pt): five columns, three at accessibility sizes, then « Pas évalué » across
/// the full width.
struct RunEffortPicker: View {
    @Binding var selection: Int?
    /// « Pas évalué » was chosen: the pill lights up, the value stays `nil`.
    @State private var choseUnset = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// A cell of the scale: a rating from 1 to 10, or « Pas évalué ».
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

    /// The lit cell: the chosen rating, « Pas évalué » if it was touched, otherwise none.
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

    /// « Évalue ton effort : sinon, Pulse l'estime ». « Note » only refers to the free text of the recap.
    static var prompt: String {
        String(localized: "Évalue ton effort : sinon, Pulse l'estime", bundle: .module)
    }

    /// « 7 sur 10 ».
    static func spoken(_ value: Int) -> String {
        PulseSpoken.outOf(value, RunRecapModel.rpeRange.upperBound)
    }

    /// The ten ratings, each with the identifier that the UI tests touch (`run.recap.rpe.7`).
    static var valueOptions: [ScalePills<Choice>.Option] {
        RunRecapModel.rpeRange.map { value in
            ScalePills.Option(value: .value(value), label: "\(value)", spokenLabel: Self.spoken(value),
                              identifier: RunIdentifiers.effortPrefix + "\(value)")
        }
    }

    /// « Pas évalué », alone on its line: its text would not fit in a rating cell.
    static var unsetOption: ScalePills<Choice>.Option {
        let label = String(localized: "Pas évalué", bundle: .module)
        return ScalePills.Option(value: .unset, label: label, spokenLabel: label, identifier: RunIdentifiers.effortUnset)
    }
}
