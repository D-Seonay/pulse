import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The splits per kilometer of a run, the last partial kilometer included (spec V2a §4.5). Each row is read in full:
/// « Kilomètre 3, 5 minutes 32 secondes ».
public struct RunSplitsList: View {
    private let splits: [RunSplit]
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(splits: [RunSplit]) {
        self.splits = splits
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(splits.enumerated()), id: \.offset) { index, split in
                row(split)
                if index < splits.count - 1 {
                    Divider().overlay(PulsePalette.line)
                }
            }
        }
    }

    /// Side by side, one under the other at accessibility text sizes.
    private func row(_ split: RunSplit) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(RunText.splitLabel(split))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(RunText.splitTime(split.seconds))
                .font(PulseFont.value(.body))
                .foregroundStyle(PulsePalette.text)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RunText.splitSpoken(split))
    }
}

#if DEBUG
#Preview("Temps par km") {
    RunSplitsList(splits: RunPreviewSupport.splits)
        .padding()
}

#Preview("Temps par km, accessibilité 3") {
    RunSplitsList(splits: RunPreviewSupport.splits)
        .padding()
        .dynamicTypeSize(.accessibility3)
}
#endif
