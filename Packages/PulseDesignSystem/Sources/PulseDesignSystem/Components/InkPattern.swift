import SwiftUI

/// The ink patterns, in the halftone language: what colors would tell apart is told apart by texture. Solid, halftone of
/// dots, diagonal hatching, empty outline, and a pale ink for what has no category. Each pattern reads in light as in dark
/// mode (the ink follows the appearance) and depends on no tint: color blindness changes nothing.
public enum InkPattern: Sendable, Hashable, CaseIterable {
    /// A solid surface, in ink.
    case solid
    /// A halftone of regular dots.
    case dots
    /// Diagonal hatching.
    case hatch
    /// An outline, the inside empty.
    case outline
    /// A solid surface in pale ink: what falls in none of the patterned categories.
    case faded

    /// The opacity of the pale ink; it keeps 3:1 on paper as on black (`InkPatternTests`).
    public static let fadedOpacity = 0.5
    /// The opacity of the hairline that borders the halftone and the hatching: it gives the exact edge of the surface.
    static let edgeOpacity = 0.45
    static let dotSpacing: CGFloat = 4.5
    static let dotRadius: CGFloat = 1.15
    static let hatchSpacing: CGFloat = 5
    static let hatchWidth: CGFloat = 1.3
    static let outlineWidth: CGFloat = 1.5

    /// Draws the pattern in `rect`. The halftone and the hatching start from the corner of the rectangle: two surfaces of the
    /// same size carry exactly the same drawing, which does not slide when the view redraws. A rectangle too thin for its
    /// pattern (a one-minute wake-up) shrinks to a stroke of ink.
    public func fill(_ rect: CGRect, in context: inout GraphicsContext, color: Color = PulsePalette.ink, cornerRadius: CGFloat = 2) {
        guard rect.width > 0, rect.height > 0 else { return }
        let radius = min(cornerRadius, min(rect.width, rect.height) / 2)
        let shape = Path(roundedRect: rect, cornerRadius: radius)
        switch self {
        case .solid:
            context.fill(shape, with: .color(color))
        case .faded:
            context.fill(shape, with: .color(color.opacity(Self.fadedOpacity)))
        case .outline:
            let width = Self.outlineWidth
            guard min(rect.width, rect.height) > 2 * width else {
                context.fill(shape, with: .color(color))
                return
            }
            let inset = rect.insetBy(dx: width / 2, dy: width / 2)
            context.stroke(Path(roundedRect: inset, cornerRadius: max(radius - width / 2, 0)), with: .color(color), lineWidth: width)
        case .dots, .hatch:
            var clipped = context
            clipped.clip(to: shape)
            if self == .dots {
                clipped.fill(Self.dotsPath(in: rect), with: .color(color))
            } else {
                clipped.stroke(Self.hatchPath(in: rect), with: .color(color), lineWidth: Self.hatchWidth)
            }
            guard min(rect.width, rect.height) > 1 else {
                context.fill(shape, with: .color(color.opacity(Self.edgeOpacity)))
                return
            }
            let inset = rect.insetBy(dx: 0.5, dy: 0.5)
            context.stroke(Path(roundedRect: inset, cornerRadius: max(radius - 0.5, 0)), with: .color(color.opacity(Self.edgeOpacity)),
                           lineWidth: 1)
        }
    }

    /// The dots of the halftone, in offset rows (`Halftone.dots`), starting from the corner of `rect`.
    static func dotsPath(in rect: CGRect) -> Path {
        Halftone.dots(in: rect.size, spacing: dotSpacing, maxRadius: dotRadius) { _ in 1 }
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// The rising hatching at 45°, spaced by `hatchSpacing`, that covers all of `rect` (it overflows: it gets clipped).
    static func hatchPath(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        var offset = -rect.height
        while offset < rect.width {
            path.move(to: CGPoint(x: rect.minX + offset, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + offset + rect.height, y: rect.minY))
            offset += hatchSpacing
        }
        return path
    }
}

/// A surface filled with an ink pattern: a legend swatch, a bar. Decorative: the name is written next to it.
public struct InkPatternFill: View {
    private let pattern: InkPattern
    private let color: Color
    private let cornerRadius: CGFloat

    public init(_ pattern: InkPattern, color: Color = PulsePalette.ink, cornerRadius: CGFloat = 3) {
        self.pattern = pattern
        self.color = color
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        Canvas { context, size in
            pattern.fill(CGRect(origin: .zero, size: size), in: &context, color: color, cornerRadius: cornerRadius)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A share of an `InkPatternBar`: its pattern and its weight (minutes, a share; only the ratio between weights counts).
public struct InkPatternSlice: Sendable, Equatable {
    public let pattern: InkPattern
    public let weight: Double

    public init(pattern: InkPattern, weight: Double) {
        self.pattern = pattern
        self.weight = weight
    }
}

/// A single bar shared between several patterns, in the given order, a thin gap between two shares. Decorative: the legend
/// placed next to it writes the values.
public struct InkPatternBar: View {
    private let slices: [InkPatternSlice]
    private let color: Color

    public init(slices: [InkPatternSlice], color: Color = PulsePalette.ink) {
        self.slices = slices
        self.color = color
    }

    public var body: some View {
        Canvas { context, size in
            let frames = InkPatternBarGeometry.frames(weights: slices.map(\.weight), width: size.width)
            for (slice, frame) in zip(slices, frames) where frame.width > 0 {
                slice.pattern.fill(CGRect(x: frame.minX, y: 0, width: frame.width, height: size.height), in: &context, color: color,
                                   cornerRadius: 3)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The geometry of `InkPatternBar`, outside the view: pure functions, tested.
enum InkPatternBarGeometry {
    static let gap: CGFloat = 2

    /// The start and the width of each share within `width` points. A share without weight has no width and takes no gap; a
    /// present share keeps at least `minimum` points, taken from the others, to stay visible.
    static func frames(weights: [Double], width: CGFloat, minimum: CGFloat = 4) -> [(minX: CGFloat, width: CGFloat)] {
        let present = weights.map { $0.isFinite && $0 > 0 ? $0 : 0 }
        let count = present.filter { $0 > 0 }.count
        let total = present.reduce(0, +)
        let available = width - gap * CGFloat(max(count - 1, 0))
        guard count > 0, total > 0, available > 0 else { return weights.map { _ in (0, 0) } }
        var widths = present.map { available * CGFloat($0 / total) }
        // Shares that are too thin are raised to the minimum; the others give the room back in proportion to their width.
        let floorWidth = min(minimum, available / CGFloat(count))
        let thin = widths.indices.filter { present[$0] > 0 && widths[$0] < floorWidth }
        if !thin.isEmpty {
            let wide = widths.indices.filter { present[$0] > 0 && widths[$0] >= floorWidth }
            let wideTotal = wide.reduce(CGFloat(0)) { $0 + widths[$1] }
            let left = available - floorWidth * CGFloat(thin.count)
            for index in thin { widths[index] = floorWidth }
            for index in wide { widths[index] = wideTotal > 0 ? max(floorWidth, left * widths[index] / wideTotal) : floorWidth }
        }
        var x: CGFloat = 0
        return widths.indices.map { index in
            guard present[index] > 0 else { return (x, 0) }
            defer { x += widths[index] + gap }
            return (x, widths[index])
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(InkPattern.allCases, id: \.self) { pattern in
            InkPatternFill(pattern).frame(width: 120, height: 24)
        }
        InkPatternBar(slices: [.init(pattern: .solid, weight: 20), .init(pattern: .dots, weight: 54),
                               .init(pattern: .hatch, weight: 24), .init(pattern: .outline, weight: 2)])
            .frame(height: 14)
    }
    .padding()
    .background(PulsePalette.surface)
}
