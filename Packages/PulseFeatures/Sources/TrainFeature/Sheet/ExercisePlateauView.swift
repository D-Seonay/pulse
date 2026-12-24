import PulseDesignSystem
import PulseServices
import SwiftUI

/// The discreet signal of a plateau, with no card around it: a title, the computation stated plainly for each exercise
/// concerned, then the three leads once. The exercise detail screen and the session recap each put it in their own card.
/// `onVariant`, if given, adds « Voir une variante ».
public struct ExercisePlateauView: View {
    /// An exercise on a plateau: its name (none in its own detail screen), the computation and, when several exercises share
    /// the leads, its variant.
    public struct Item {
        let name: String?
        let explanation: String
        let spokenExplanation: String
        let variant: String?

        public init(name: String?, plateau: ExercisePlateau, calendar: Calendar, variant: String? = nil) {
            self.name = name
            explanation = plateau.explanation(calendar: calendar)
            spokenExplanation = plateau.explanation(calendar: calendar, spoken: true)
            self.variant = variant
        }
    }

    private let title: String
    private let items: [Item]
    private let tips: [String]
    private let variantName: String?
    private let onVariant: (() -> Void)?

    /// `variantName` feeds the variant lead; with several exercises, each `Item` carries its own.
    public init(title: String, items: [Item], variantName: String?, onVariant: (() -> Void)? = nil) {
        self.title = title
        self.items = items
        tips = ExercisePlateau.tips(variant: variantName)
        self.variantName = variantName
        self.onVariant = onVariant
    }

    /// The plateau of a single exercise, in its detail screen.
    public init(title: String, plateau: ExercisePlateau, variantName: String?, calendar: Calendar,
                onVariant: (() -> Void)? = nil) {
        self.init(title: title, items: [Item(name: nil, plateau: plateau, calendar: calendar)], variantName: variantName,
                  onVariant: onVariant)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
            } icon: {
                Image(systemName: "chart.line.flattrend.xyaxis")
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityHidden(true)
            }
            .accessibilityAddTraits(.isHeader)
            ForEach(items.indices, id: \.self) { index in
                item(items[index])
            }
            Text(String(localized: "Pistes, une à la fois", bundle: .module))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(tips.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "\(index + 1).")
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityHidden(true)
                        Text(tips[index])
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(String(localized: "Piste \(index + 1) : \(tips[index])", bundle: .module))
                }
            }
            if let variantName, let onVariant {
                Button(action: onVariant) {
                    Text(String(localized: "Voir une variante : \(variantName)", bundle: .module))
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(PulseDesignSystem.LinkButtonStyle())
                .frame(minHeight: 44)
                .accessibilityHint(String(localized: "Ouvre la fiche de l'exercice", bundle: .module))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The exercise name (if there is one), the computation, then its variant when the leads are shared.
    private func item(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let name = item.name {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
            }
            Text(item.explanation)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(item.spokenExplanation)
            if let variant = item.variant {
                Text(String(localized: "Variante possible : \(variant).", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
    }
}
