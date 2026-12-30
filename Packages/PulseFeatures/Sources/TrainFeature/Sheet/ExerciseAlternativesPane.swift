import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The content's alternatives, each with what it works differently from the exercise on the detail screen; tapping one
/// opens its detail screen.
struct AlternativesPane: View {
    let base: ExerciseInfo?
    let alternatives: [ExerciseInfo]
    let onOpen: (ExerciseReference) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if alternatives.isEmpty {
                Text(String(localized: "Aucune alternative pour cet exercice.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
            ForEach(alternatives) { alternative in
                Button { onOpen(alternative.reference) } label: { row(alternative) }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(alternative))
                    .accessibilityHint(String(localized: "Ouvre la fiche de l'exercice", bundle: .module))
                    .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func row(_ alternative: ExerciseInfo) -> some View {
        ObsidianCard {
            HStack(spacing: PulseSpacing.md) {
                VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                    Text(alternative.name)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .multilineTextAlignment(.leading)
                    Text(subtitle(alternative))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .multilineTextAlignment(.leading)
                    if let change = change(alternative) {
                        Label {
                            Text(change)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(PulsePalette.text)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(PulsePalette.muted)
                        }
                        .padding(.top, PulseSpacing.xs)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: PulseMetrics.minTapTarget)
        }
    }

    private func subtitle(_ alternative: ExerciseInfo) -> String {
        "\(alternative.pattern.localizedName) · \(TrainText.equipmentInLine(alternative.equipment.localizedName))"
    }

    private func spoken(_ alternative: ExerciseInfo) -> String {
        let summary = TrainText.alternativeSpoken(name: alternative.name, pattern: alternative.pattern.localizedName,
                                                  equipment: alternative.equipment.localizedName)
        guard let change = change(alternative) else { return summary }
        return "\(summary). \(change)"
    }

    /// « Plus : Triceps · Moins : Pectoraux · Un côté à la fois », or « Mêmes muscles principaux · Trajectoire guidée » when
    /// only the equipment changes.
    private func change(_ alternative: ExerciseInfo) -> String? {
        guard let base else { return nil }
        let difference = ExerciseDifference(from: base, to: alternative)
        var parts: [String] = []
        if difference.sameTarget {
            parts.append(String(localized: "Mêmes muscles principaux", bundle: .module))
        } else {
            if !difference.more.isEmpty {
                parts.append(String(localized: "Plus : \(muscles(difference.more))", bundle: .module))
            }
            if !difference.less.isEmpty {
                parts.append(String(localized: "Moins : \(muscles(difference.less))", bundle: .module))
            }
        }
        parts += [difference.equipment?.title, Self.sidesTitle(difference.unilateral), Self.jointsTitle(difference.compound)]
            .compactMap { $0 }
        return parts.joined(separator: " · ")
    }

    private func muscles(_ muscles: [Muscle]) -> String {
        muscles.map(\.localizedName).joined(separator: ", ")
    }

    private static func sidesTitle(_ unilateral: Bool?) -> String? {
        unilateral.map {
            $0 ? String(localized: "Un côté à la fois", bundle: .module) : String(localized: "Les deux côtés ensemble", bundle: .module)
        }
    }

    private static func jointsTitle(_ compound: Bool?) -> String? {
        compound.map {
            $0 ? String(localized: "Polyarticulaire", bundle: .module) : String(localized: "Mouvement isolé", bundle: .module)
        }
    }
}

private extension ExerciseDifference.EquipmentShift {
    var title: String {
        switch self {
        case .guided: String(localized: "Trajectoire guidée", bundle: .module)
        case .constantTension: String(localized: "Tension constante", bundle: .module)
        case .independentArms: String(localized: "Chaque bras travaille seul", bundle: .module)
        case .freeWeight: String(localized: "Plus de stabilisation", bundle: .module)
        }
    }
}
