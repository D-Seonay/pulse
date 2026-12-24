import PulseDesignSystem
import SwiftUI

/// The star that marks an exercise as a favorite or removes it: filled in ink when a favorite, empty and discreet otherwise, 44-point
/// touch target.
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
