import PulseDesignSystem
import SwiftUI

/// L'étoile qui met un exercice en favori ou l'en retire : pleine à l'encre en favori, vide et discrète sinon, zone de toucher
/// de 44 points.
struct FavoriteStar: View {
    let name: String
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.body.weight(.semibold))
                .foregroundStyle(isFavorite ? PulsePalette.text : PulsePalette.muted)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? String(localized: "Retirer \(name) des favoris", bundle: .module)
                                       : String(localized: "Ajouter \(name) aux favoris", bundle: .module))
        .sensoryFeedback(.selection, trigger: isFavorite)
    }
}
