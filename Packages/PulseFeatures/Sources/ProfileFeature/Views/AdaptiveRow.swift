import SwiftUI

/// A side-by-side row that turns into a column at accessibility sizes, so that neither the title nor the value is cut off.
/// The content receives `isLarge`: it places its row `Spacer` only when the row is not a column.
struct AdaptiveRow<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder let content: (_ isLarge: Bool) -> Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: spacing))
        layout { content(isLarge) }
    }
}
