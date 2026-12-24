import SwiftUI

/// A card of rows: several entries of the same section in a single obsidian card, separated by a hairline. Each row sets
/// its margins with `pulseListRow()`; the card has none, so that a row background (the current day) runs from one edge to
/// the other.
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
                        // Edge to edge: an inset hairline would leave a notch at the edge of a tinted row.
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
    /// The margins of a `PulseListCard` row: full width, at least 44 pt tall, the whole row is tappable. `tinted` sets a light
    /// background from one edge of the card to the other (the current day).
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
