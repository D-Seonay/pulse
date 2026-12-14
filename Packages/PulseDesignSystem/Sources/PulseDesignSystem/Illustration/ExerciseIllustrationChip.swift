import PulseDomain
import SwiftUI

/// La vignette d'un exercice dans une liste : sa silhouette au départ du mouvement, dans le rond cerclé d'`IconChip`, ou le
/// symbole du mouvement (#177) quand l'exercice n'a pas d'illustration. Décorative : la ligne qui la porte se lit déjà.
public struct ExerciseIllustrationChip: View {
    private let illustration: ExerciseIllustration?
    private let equipment: Equipment
    private let fallbackSystemName: String
    private let baseSize: CGFloat
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 40

    public init(illustration: ExerciseIllustration?, equipment: Equipment, fallbackSystemName: String, size: CGFloat = 40) {
        self.illustration = illustration
        self.equipment = equipment
        self.fallbackSystemName = fallbackSystemName
        baseSize = size
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    /// Comme `IconChip` : suit Dynamic Type sans dépasser le double de sa taille de base.
    private var size: CGFloat {
        min(scaledSize, baseSize * 2)
    }

    public var body: some View {
        if let illustration {
            ExerciseIllustrationView(illustration: illustration, equipment: equipment, style: .thumbnail)
                .padding(size * 0.14)
                .frame(width: size, height: size)
                .background(Circle().strokeBorder(PulsePalette.ink.opacity(0.16), lineWidth: 1))
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            IconChip(systemName: fallbackSystemName, size: baseSize)
        }
    }
}
