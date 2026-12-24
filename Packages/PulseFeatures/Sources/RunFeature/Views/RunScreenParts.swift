import PulseDesignSystem
import SwiftUI

/// The error message of a run screen (start, run, recap), under its content, in the signal color. Nothing without a
/// message.
struct RunErrorLine: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(PulsePalette.signal)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    /// Anchors the buttons of a run screen (« Partir », « Pause » and « Terminer », « Enregistrer » and « Supprimer ») under
    /// the scrolling content, with the same margins everywhere. `opaque` puts the screen background behind them, when the content
    /// must not show through (the note field of the recap).
    func runActionBar(opaque: Bool = false, @ViewBuilder _ actions: () -> some View) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            actions()
                .padding(.horizontal, PulseMetrics.spacing)
                .padding(.vertical, 8)
                .background(opaque ? PulsePalette.background : Color.clear)
        }
    }
}
