import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Les trois tuiles de tendance sur 14 jours, par rangées de deux ; une tuile seule sur sa rangée (la troisième) prend toute la
/// largeur, sans trou à côté. Une seule colonne dès les grandes tailles de texte (xxxLarge).
struct TrendTilesView: View {
    let tiles: [TrendTile]
    /// Ouvre l'écran Nuit : la tuile Sommeil devient un bouton. Nul tant qu'aucune nuit n'est montrée.
    var onOpenSleep: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rowStarts, id: \.self) { start in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(tiles[start..<min(start + columnCount, tiles.count)]), id: \.factor) { tile in
                        tileView(tile)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                // Two tiles on a row share the taller one's height, even when one title wraps onto two lines.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func tileView(_ tile: TrendTile) -> some View {
        if tile.factor == .sleep, let onOpenSleep {
            // Pressée comme les autres cartes qui s'ouvrent, avec un chevron : la tuile dit qu'elle se touche.
            Button(action: onOpenSleep) {
                TrendTileView(tile: tile, opens: true)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityHint(String(localized: "Ouvre le détail des nuits", bundle: .module))
            .accessibilityIdentifier(TodayIdentifiers.sleepTile)
        } else {
            TrendTileView(tile: tile)
        }
    }

    private var columnCount: Int {
        dynamicTypeSize >= .xxxLarge ? 1 : 2
    }

    /// L'indice de la première tuile de chaque rangée.
    private var rowStarts: [Int] {
        Array(stride(from: 0, to: tiles.count, by: columnCount))
    }
}

/// Le titre, la valeur et la courbe d'une tendance. VoiceOver lit une seule phrase, la courbe est muette.
private struct TrendTileView: View {
    let tile: TrendTile
    /// Un chevron en haut à droite : la tuile ouvre un détail.
    var opens = false
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(tile.title)
                        .pulseEyebrow()
                        .fixedSize(horizontal: false, vertical: true)
                    if opens {
                        Spacer(minLength: 0)
                        RowChevron()
                    }
                }
                Text(tile.valueText)
                    .font(PulseFont.value(.title, weight: .regular))
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Sparkline(values: tile.values, color: color)
                    .frame(height: 36)
                    .padding(.top, 6)
                    // In a tile stretched to its neighbour's height, the curve stays at the bottom, level with the other one.
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.accessibilityLabel)
    }

    private var color: Color {
        switch tile.factor {
        case .hrv: Color(PulsePalette.accent(for: theme).accent)
        case .restingHeartRate: PulsePalette.text2
        case .sleep: PulsePalette.run
        }
    }
}

private enum TrendTilesPreview {
    static let tiles = [
        TrendTile(factor: .hrv, title: "Variabilité, 14 jours", valueText: "44 ms",
                  values: [46, 48, 45, 47, 50, 49, 46, 48, 47, nil, 45, 44, 43, 44],
                  accessibilityLabel: "Variabilité, 14 jours, dernière valeur 44 millisecondes, tendance stable"),
        TrendTile(factor: .restingHeartRate, title: "FC repos, 14 jours", valueText: "54 bpm",
                  values: [50, 51, 50, 52, 51, 50, 52, 53, 52, 54, 53, 54, 55, 54],
                  accessibilityLabel: "Fréquence cardiaque au repos, 14 jours, dernière valeur 54 battements par minute, "
                      + "tendance en hausse"),
        TrendTile(factor: .sleep, title: "Sommeil, 14 jours", valueText: "7 h 12",
                  values: [440, 420, 450, 430, 400, 380, 440, 460, 430, 420, 410, 400, 390, 432],
                  accessibilityLabel: "Sommeil, 14 jours, moyenne 7 heures 12 minutes, tendance stable")
    ]
}

#Preview("Tuiles de tendance") {
    TrendTilesView(tiles: TrendTilesPreview.tiles)
        .padding()
        .background(PulsePalette.background)
}

#Preview("Tuiles de tendance, accessibilité 3") {
    TrendTilesView(tiles: TrendTilesPreview.tiles)
        .padding()
        .background(PulsePalette.background)
        .dynamicTypeSize(.accessibility3)
}
