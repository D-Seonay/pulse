import SwiftUI

/// `PulseListCard` for a long list (the exercise library): the same card and the same hairlines, but the rows are built as
/// the user scrolls (`LazyVStack`) instead of all being drawn on opening. To place in a `ScrollView`.
public struct PulseLazyListCard<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    private let data: Data
    private let row: (Data.Element) -> Row

    public init(_ data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.row = row
    }

    public var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.element.id) { index, element in
                if index > 0 {
                    // Edge to edge, like `PulseListCard`.
                    PulsePalette.line
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
                row(element)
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
