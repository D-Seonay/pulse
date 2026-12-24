import PulseDomain
import SwiftUI

/// The thumbnail of an exercise in a list: its figure at the start of the movement, in the ringed circle of `IconChip`, or
/// the movement symbol (#177) when the exercise has no illustration. Decorative: the line that holds it is already read.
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

    /// Like `IconChip`: follows Dynamic Type without exceeding twice its base size.
    private var size: CGFloat {
        min(scaledSize, baseSize * 2)
    }

    public var body: some View {
        if let illustration {
            ExerciseIllustrationView(illustration: illustration, equipment: equipment, style: .thumbnail)
                .padding(size * 0.14)
                .frame(width: size, height: size)
                .background(Circle().strokeBorder(PulsePalette.stroke, lineWidth: 1))
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            IconChip(systemName: fallbackSystemName, size: baseSize)
        }
    }
}
