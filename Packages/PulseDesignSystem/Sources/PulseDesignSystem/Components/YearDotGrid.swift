import SwiftUI

/// La grille d'une année, dans le langage de la matrice d'assiduité : une colonne de sept points par semaine (lundi en haut),
/// le rayon d'un point dit le niveau d'un jour, de 0 (un point pâle, jour sans séance) à 4. Un jour encore à venir (niveau
/// négatif) n'est qu'une trace ; un jour `nil` (hors de la période) n'est pas dessiné. Les colonnes de `highlighted` (la
/// meilleure série) prennent la couleur `highlight`. `reveal` (0…1) balaie la grille de gauche à droite : les points d'une
/// colonne grossissent jusqu'à leur taille quand la vague passe (1 : tout est dessiné). Décorative : la vue qui la pose dit
/// les chiffres.
public struct YearDotGrid: View {
    /// Le pas d'une colonne ne dépasse pas cette taille : une année courte ne s'étire pas en gros points.
    nonisolated public static let maxPitch: CGFloat = 12

    private let weeks: [[Int?]]
    private let highlighted: Set<Int>
    private let ink: Color
    private let highlight: Color
    private let reveal: Double

    public init(weeks: [[Int?]], highlighted: Set<Int> = [], ink: Color = PulsePalette.ink, highlight: Color = PulsePalette.signal,
                reveal: Double = 1) {
        self.weeks = weeks
        self.highlighted = highlighted
        self.ink = ink
        self.highlight = highlight
        self.reveal = reveal
    }

    public var body: some View {
        Canvas { context, size in
            guard !weeks.isEmpty else { return }
            let pitch = Self.pitch(width: size.width, columns: weeks.count)
            var upcoming = Path()
            var faint = Path()
            var filled = Path()
            var accent = Path()
            for (column, week) in weeks.enumerated() {
                let scale = Self.revealScale(column: column, columns: weeks.count, reveal: reveal)
                guard scale > 0 else { continue }
                for (row, level) in week.prefix(7).enumerated() {
                    guard let level else { continue }
                    let center = CGPoint(x: pitch * (CGFloat(column) + 0.5), y: pitch * (CGFloat(row) + 0.5))
                    let radius = Self.radius(level: level, pitch: pitch) * scale
                    let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
                    if level < 0 {
                        upcoming.addPath(dot)
                    } else if level == 0 {
                        faint.addPath(dot)
                    } else if highlighted.contains(column) {
                        accent.addPath(dot)
                    } else {
                        filled.addPath(dot)
                    }
                }
            }
            context.fill(upcoming, with: .color(ink.opacity(0.16)))
            // Un jour sans séance reste à 3:1 sur la surface et la page, dans les deux apparences.
            context.fill(faint, with: .color(ink.opacity(0.5)))
            context.fill(filled, with: .color(ink))
            context.fill(accent, with: .color(highlight))
        }
        .aspectRatio(CGFloat(max(weeks.count, 1)) / 7, contentMode: .fit)
        .frame(maxWidth: CGFloat(max(weeks.count, 1)) * Self.maxPitch)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Le pas d'une colonne (et d'une rangée) : la largeur partagée entre les colonnes, au plus `maxPitch`.
    nonisolated static func pitch(width: CGFloat, columns: Int) -> CGFloat {
        guard width.isFinite, width > 0, columns > 0 else { return 0 }
        return min(width / CGFloat(columns), maxPitch)
    }

    /// La taille d'une colonne (0…1) quand le balayage en est à `reveal` : une vague large de quelques colonnes traverse la
    /// grille, chaque colonne grandit pendant qu'elle passe ; tout est à 1 quand `reveal` vaut 1.
    nonisolated static func revealScale(column: Int, columns: Int, reveal: Double) -> CGFloat {
        guard reveal < 1 else { return 1 }
        let width = 8.0
        let front = max(reveal, 0) * (Double(columns) + width)
        return CGFloat(min(max((front - Double(column)) / width, 0), 1))
    }

    /// Le rayon d'un point : un point pâle à 0, puis de plus en plus gros jusqu'au niveau 4, qui touche presque ses voisins.
    nonisolated static func radius(level: Int, pitch: CGFloat) -> CGFloat {
        let shares: [CGFloat] = [0.16, 0.24, 0.31, 0.38, 0.45]
        return pitch * shares[min(max(level, 0), shares.count - 1)]
    }
}

#Preview {
    YearDotGrid(weeks: (0..<53).map { week in (0..<7).map { day in week == 0 && day < 3 ? nil : (week * 7 + day) % 5 } },
                highlighted: Set(10..<22))
        .padding()
        .background(PulsePalette.surface)
}
