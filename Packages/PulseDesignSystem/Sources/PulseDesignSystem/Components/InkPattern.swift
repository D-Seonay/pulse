import SwiftUI

/// Les motifs à l'encre, dans le langage de la trame : ce qui distinguerait des couleurs se distingue par la matière. Plein,
/// trame de points, hachures diagonales, contour vide, et une encre pâle pour ce qui n'a pas de catégorie. Chaque motif se
/// lit en clair comme en sombre (l'encre suit l'apparence) et ne dépend d'aucune teinte : un daltonisme n'y change rien.
public enum InkPattern: Sendable, Hashable, CaseIterable {
    /// Une surface pleine, à l'encre.
    case solid
    /// Une trame de points réguliers.
    case dots
    /// Des hachures diagonales.
    case hatch
    /// Un contour, l'intérieur vide.
    case outline
    /// Une surface pleine à l'encre pâle : ce qui n'entre dans aucune des catégories à motif.
    case faded

    /// L'opacité de l'encre pâle ; elle garde 3:1 sur le papier comme sur le noir (`InkPatternTests`).
    public static let fadedOpacity = 0.5
    /// L'opacité du filet qui borde la trame et les hachures : il donne le bord exact de la surface.
    static let edgeOpacity = 0.45
    static let dotSpacing: CGFloat = 4.5
    static let dotRadius: CGFloat = 1.15
    static let hatchSpacing: CGFloat = 5
    static let hatchWidth: CGFloat = 1.3
    static let outlineWidth: CGFloat = 1.5

    /// Dessine le motif dans `rect`. La trame et les hachures partent du coin du rectangle : deux surfaces de même taille
    /// portent exactement le même dessin, qui ne glisse pas quand la vue se redessine. Un rectangle trop mince pour son motif
    /// (un réveil d'une minute) se réduit à un trait d'encre.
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

    /// Les points de la trame, en rangées décalées (`Halftone.dots`), à partir du coin de `rect`.
    static func dotsPath(in rect: CGRect) -> Path {
        Halftone.dots(in: rect.size, spacing: dotSpacing, maxRadius: dotRadius) { _ in 1 }
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// Les hachures montantes à 45°, espacées de `hatchSpacing`, qui couvrent tout `rect` (elles débordent : on les rogne).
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

/// Une surface remplie d'un motif à l'encre : la pastille d'une légende, une barre. Décorative : le nom est écrit à côté.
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

/// Une part d'une `InkPatternBar` : son motif et son poids (des minutes, une part ; seul le rapport entre les poids compte).
public struct InkPatternSlice: Sendable, Equatable {
    public let pattern: InkPattern
    public let weight: Double

    public init(pattern: InkPattern, weight: Double) {
        self.pattern = pattern
        self.weight = weight
    }
}

/// Une seule barre partagée entre plusieurs motifs, dans l'ordre donné, un mince intervalle entre deux parts. Décorative : la
/// légende posée à côté écrit les valeurs.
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

/// La géométrie de `InkPatternBar`, hors de la vue : des fonctions pures, testées.
enum InkPatternBarGeometry {
    static let gap: CGFloat = 2

    /// Le début et la largeur de chaque part dans `width` points. Une part sans poids n'a pas de largeur et ne prend pas
    /// d'intervalle ; une part présente garde au moins `minimum` points, pris sur les autres, pour rester visible.
    static func frames(weights: [Double], width: CGFloat, minimum: CGFloat = 4) -> [(minX: CGFloat, width: CGFloat)] {
        let present = weights.map { $0.isFinite && $0 > 0 ? $0 : 0 }
        let count = present.filter { $0 > 0 }.count
        let total = present.reduce(0, +)
        let available = width - gap * CGFloat(max(count - 1, 0))
        guard count > 0, total > 0, available > 0 else { return weights.map { _ in (0, 0) } }
        var widths = present.map { available * CGFloat($0 / total) }
        // Les parts trop minces sont remontées au minimum ; les autres rendent la place au prorata de leur largeur.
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
