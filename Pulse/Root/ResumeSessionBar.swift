import LiveSessionFeature
import PulseDesignSystem
import PulseServices
import SwiftUI

/// The « Reprendre la séance » banner at the top of the tabs before iOS 26.1 (after that, `ResumeSessionAccessory` under
/// the tabs), when a session is in progress without being on screen (after a relaunch): its title, duration and
/// progress; during a rest, the ring, « Repos », the next set and the time left (`ResumeSessionLabel`). Below,
/// « Reprendre » and « Abandonner », confirmed, which keeps the validated sets (spec M4 §16).
struct ResumeSessionBar: View {
    /// What the UI test taps to resume the session after a forced stop.
    static let resumeIdentifier = "session.resume"

    /// The session in progress, read from the coordinator: a set validated elsewhere (Live Activity) changes it.
    let session: LiveSession
    let onResume: () -> Void
    let onAbandon: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var confirmsAbandon = false

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                // VoiceOver reads the banner as one element, on « Reprendre »: the text is not read a second time.
                ResumeSessionLabel(session: session, style: .card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                buttons
            }
        }
        .accessibilityIdentifier(LiveSessionIdentifiers.resumeBanner)
        .confirmationDialog(String(localized: "Abandonner la séance ?"), isPresented: $confirmsAbandon,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner"), role: .destructive, action: onAbandon)
            Button(String(localized: "Continuer la séance"), role: .cancel) {}
        } message: {
            Text(String(localized: "Les séries validées sont gardées, les autres ne sont pas enregistrées."))
        }
    }

    /// Side by side, one under the other at accessibility text sizes.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button(String(localized: "Reprendre"), action: onResume)
                .buttonStyle(PrimaryButtonStyle())
                .resumeSessionSpoken(session)
            Button(String(localized: "Abandonner")) { confirmsAbandon = true }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityLabel(String(localized: "Abandonner la séance"))
                .accessibilityIdentifier(LiveSessionIdentifiers.abandonBannerButton)
        }
    }
}

#if DEBUG
extension ResumeSessionBar {
    /// A 30-minute session, for the banner and accessory previews.
    static var previewSession: LiveSession {
        LiveSession(title: "Push", startedAt: Date(timeIntervalSinceNow: -1_800), lastActionAt: Date())
    }
}

#Preview("Reprendre la séance, accessibilité 3") {
    ResumeSessionBar(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
        .padding()
        .background(PulsePalette.background)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Reprendre la séance") {
    ResumeSessionBar(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
        .padding()
        .background(PulsePalette.background)
}
#endif
