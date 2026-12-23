import SwiftUI

/// A halftone bar: a row of small pale dots across the whole width, big filled dots up to the value. It compares the rows
/// of a list at a glance. Decorative: the row writes the number next to it.
public struct DotBar: View {
    static let spacing: CGFloat = 6
    static let radius: CGFloat = 2.2
    static let trackRadius: CGFloat = 1.1

    private let fraction: Double
    private let color: Color

    /// `fraction`: the filled share of the bar, from 0 to 1.
    public init(fraction: Double, color: Color = PulsePalette.ink) {
        self.fraction = fraction
        self.color = color
    }

    public var body: some View {
        Canvas { context, size in
            let count = Self.dotCount(width: size.width)
            let filled = Self.filledCount(fraction: fraction, count: count)
            var track = Path()
            var value = Path()
            for index in 0..<count {
                let center = CGPoint(x: Self.spacing * (CGFloat(index) + 0.5), y: size.height / 2)
                let radius = index < filled ? Self.radius : Self.trackRadius
                let dot = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
                if index < filled { value.addEllipse(in: dot) } else { track.addEllipse(in: dot) }
            }
            // The pale of the unlit dots of `DotScale`.
            context.fill(track, with: .color(PulsePalette.faint))
            context.fill(value, with: .color(color))
        }
        .frame(height: 2 * Self.radius + 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The number of dots that fit in `width`.
    nonisolated static func dotCount(width: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return 0 }
        return Int(width / spacing)
    }

    /// The number of filled dots: the rounded share, at least one as soon as the value is not zero.
    nonisolated static func filledCount(fraction: Double, count: Int) -> Int {
        guard fraction.isFinite, fraction > 0, count > 0 else { return 0 }
        return min(count, max(1, Int((min(fraction, 1) * Double(count)).rounded())))
    }
}

#Preview {
    VStack(spacing: 10) {
        DotBar(fraction: 1)
        DotBar(fraction: 0.5, color: PulsePalette.signal)
        DotBar(fraction: 0)
    }
    .padding()
    .background(PulsePalette.surface)
}
