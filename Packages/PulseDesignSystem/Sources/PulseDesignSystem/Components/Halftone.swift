import SwiftUI

/// The halftone of dots, the pattern of the « Argentique » direction: a grid of dots whose radius gives the intensity, like
/// a photo printed in halftone: black ink on paper, silver on black. A single path filled at once, to stay light even
/// with thousands of dots.
public struct HalftoneField: View {
    private let spacing: CGFloat
    private let maxRadius: CGFloat
    private let color: Color
    private let light: @Sendable (CGPoint) -> Double

    /// `light` gives the light (0…1) at a point expressed as a share of the rectangle (0…1 on each axis).
    public init(spacing: CGFloat = 7, maxRadius: CGFloat? = nil, color: Color = PulsePalette.ink,
                light: @escaping @Sendable (CGPoint) -> Double) {
        self.spacing = spacing
        self.maxRadius = maxRadius ?? spacing * 0.46
        self.color = color
        self.light = light
    }

    public var body: some View {
        Canvas { context, size in
            context.fill(Halftone.dots(in: size, spacing: spacing, maxRadius: maxRadius, light: light), with: .color(color))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

public enum Halftone {
    /// The dots of the halftone, rows offset by half a step like a real halftone. A dot under 0.15 pt is not drawn.
    public static func dots(in size: CGSize, spacing: CGFloat, maxRadius: CGFloat,
                            light: (CGPoint) -> Double) -> Path {
        var path = Path()
        guard spacing > 0, size.width > 0, size.height > 0 else { return path }
        let rowStep = spacing * 0.866
        var row = 0
        var y = rowStep / 2
        while y < size.height {
            var x = row.isMultiple(of: 2) ? spacing / 2 : spacing
            while x < size.width {
                let level = min(max(light(CGPoint(x: x / size.width, y: y / size.height)), 0), 1)
                let radius = maxRadius * CGFloat(level.squareRoot())
                if radius >= 0.15 {
                    path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
                }
                x += spacing
            }
            y += rowStep
            row += 1
        }
        return path
    }

    /// What remains of the halftone at a point (in points) near rectangles to clear: 0 inside a rectangle widened by `margin`,
    /// then a soft rise up to 1 at `margin + feather` from its edge. The dots shrink down to the text instead of stopping dead.
    public static func clearance(at point: CGPoint, around rects: [CGRect], margin: CGFloat = 4, feather: CGFloat = 18) -> Double {
        var clearance = 1.0
        for rect in rects {
            let dx = max(rect.minX - margin - point.x, 0, point.x - rect.maxX - margin)
            let dy = max(rect.minY - margin - point.y, 0, point.y - rect.maxY - margin)
            let distance = Double((dx * dx + dy * dy).squareRoot())
            let ramp = feather > 0 ? min(distance / Double(feather), 1) : (distance > 0 ? 1 : 0)
            clearance = min(clearance, ramp * ramp * (3 - 2 * ramp))
            if clearance == 0 { return 0 }
        }
        return clearance
    }

    /// A soft light source: 1 at the center, fading out in a bell shape over `spread` (as a share of the rectangle).
    public static func glow(at point: CGPoint, center: CGPoint, spread: Double) -> Double {
        let dx = Double(point.x - center.x)
        let dy = Double(point.y - center.y)
        return exp(-(dx * dx + dy * dy) / (2 * spread * spread))
    }
}

#Preview {
    HalftoneField { point in Halftone.glow(at: point, center: CGPoint(x: 0.8, y: 0.15), spread: 0.4) }
        .frame(height: 300)
        .background(.black)
}
