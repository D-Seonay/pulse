import PulseDesignSystem
import SwiftUI

/// The question at the top of the « Séance du jour » card the day after a missed session: do yesterday's, or keep today's.
/// A catch-up error is shown below.
struct CatchUpPrompt: View {
    let content: CatchUpPromptContent
    let error: String?
    var isBusy = false
    let onAccept: () -> Void
    let onKeep: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // A question that reads as a sentence, not an instrument label.
            Text(content.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            buttons
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
            }
            Divider()
        }
        // The message appears under the buttons, on the card that stays there: the announcement follows its change.
        .pulseAnnounceError(error)
    }

    /// Side by side, stacked at accessibility sizes.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PulseSpacing.sm))
            : AnyLayout(HStackLayout(spacing: PulseSpacing.sm))
        return layout {
            Button(content.acceptButton, action: onAccept)
                .buttonStyle(SecondaryButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(TodayIdentifiers.catchUpAccept)
                .accessibilityHint(content.acceptHint)
            Button(content.keepButton, action: onKeep)
                .buttonStyle(SecondaryButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(TodayIdentifiers.catchUpKeep)
        }
    }
}
