import SwiftUI

/// Une carte de lignes : plusieurs entrées d'une même section dans une seule carte obsidienne, séparées d'un filet. Chaque
/// ligne pose ses marges avec `pulseListRow()` ; la carte n'en a pas, pour qu'un fond de ligne (le jour courant) aille d'un bord
/// à l'autre.
public struct PulseListCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        // D'un bord à l'autre : un filet en retrait laisserait une encoche au bord d'une ligne teintée.
                        PulsePalette.line
                            .frame(height: 1)
                            .accessibilityHidden(true)
                    }
                    row
                }
            }
        }
        .foregroundStyle(PulsePalette.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PulsePalette.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LitEdge.gradient(), lineWidth: 1))
        .shadow(color: PulsePalette.cardShadow, radius: 16, y: 6)
        .accessibilityElement(children: .contain)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radius, style: .continuous)
    }
}

public extension View {
    /// Les marges d'une ligne de `PulseListCard` : pleine largeur, au moins 44 pt de haut, toute la ligne se touche. `tinted`
    /// pose un fond léger d'un bord à l'autre de la carte (le jour courant).
    func pulseListRow(tinted: Bool = false) -> some View {
        padding(.horizontal, PulseMetrics.spacing)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(tinted ? PulsePalette.surface2.opacity(0.7) : Color.clear)
            .contentShape(Rectangle())
    }
}

#Preview("Carte de lignes") {
    PulseListCard {
        Text("Bibliothèque d'exercices").font(.headline).pulseListRow()
        Text("Historique").font(.headline).pulseListRow(tinted: true)
        Text("Séance libre").font(.headline).pulseListRow()
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.background)
}
