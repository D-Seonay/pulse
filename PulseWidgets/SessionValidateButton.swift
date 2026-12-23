import PulseLiveActivity
import SwiftUI
import WidgetFeature

extension SessionActivityModel {
    /// The set that « Valider » checks off: outside rest only, and when the app supplied one (a past session has no Live Activity,
    /// a set without load or reps is entered in the app).
    var validateSetID: UUID? {
        restInterval == nil ? content.nextSetID : nil
    }
}

/// « Valider »: checks the next displayed set without opening the app; the app then starts rest and updates the Live Activity. It keeps
/// its width next to the next set, which is truncated before it.
struct SessionValidateButton: View {
    let setID: UUID
    let nextSet: String?
    var height: CGFloat = 44

    var body: some View {
        Button(intent: ValidateSetIntent(setID: setID)) {
            Label(SessionActivityText.validateTitle, systemImage: "checkmark")
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: height)
                .foregroundStyle(SessionActivityStyle.accentInk)
                .background(SessionActivityStyle.accent, in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(SessionActivityText.validateLabel(nextSet: nextSet))
    }
}

/// Outside rest, the next set and « Valider » on one line, at the button's height: the Live Activity keeps the room it had with
/// the next set alone.
struct SessionValidateRow: View {
    let setID: UUID
    let nextSet: String?
    let lineLimit: Int
    let height: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            if let nextSet {
                SessionNextSetText(nextSet: nextSet, lineLimit: lineLimit)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            SessionValidateButton(setID: setID, nextSet: nextSet, height: height)
        }
    }
}
