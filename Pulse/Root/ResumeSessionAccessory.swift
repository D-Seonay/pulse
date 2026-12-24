import LiveSessionFeature
import PulseDesignSystem
import PulseServices
import SwiftUI

/// « Reprendre la séance » in the tab bar accessory (iOS 26.1), when a session is in progress without being on screen.
/// Expanded above the bar: the title, duration and progress, « Reprendre » and the « Abandonner » cross; during a rest,
/// the ring, « Repos », the next set and the time left. Collapsed in the bar reduced by scrolling: « Repos · 0:48 »
/// or the title alone; « Abandonner » stays in the context menu and in the VoiceOver actions. The content is
/// `ResumeSessionLabel` (LiveSessionFeature); the abandon is confirmed in the tabs, as from the banner.
struct ResumeSessionAccessory: View {
    /// The session in progress, read from the coordinator: a set validated elsewhere (Live Activity) changes it.
    let session: LiveSession
    let onResume: () -> Void
    /// Asks to abandon: the tabs confirm it before abandoning.
    let onAbandon: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool { placement == .inline }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onResume) {
                ResumeSessionLabel(session: session, style: isInline ? .inline : .expanded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .resumeSessionSpoken(session)
            .accessibilityAction(named: Text(String(localized: "Abandonner la séance")), onAbandon)
            if !isInline {
                Button(action: onAbandon) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Abandonner la séance"))
                .accessibilityIdentifier(LiveSessionIdentifiers.abandonBannerButton)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, isInline ? 16 : 4)
        // The accessory has the fixed height of the tab bar: the text stops growing there at large sizes, on one line.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .contextMenu {
            Button(String(localized: "Abandonner la séance"), systemImage: "xmark", role: .destructive, action: onAbandon)
        }
        // Accessibility container, like `ObsidianCard`: without it, the banner identifier would be copied onto the buttons
        // and hide `session.resume`, which the UI tests look for.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.resumeBanner)
    }
}

extension View {
    /// A single element for VoiceOver: « Reprendre la séance », then « Push, 12 minutes, 4 séries sur 19 » or « Push, repos,
    /// 48 secondes, ensuite… », read on demand. The time moves on its own: `updatesFrequently` keeps it from being
    /// announced every second.
    func resumeSessionSpoken(_ session: LiveSession) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Reprendre la séance"))
            .accessibilityValue(ResumeSessionLabel.spokenValue(for: session))
            .accessibilityAddTraits([.isButton, .updatesFrequently])
            .accessibilityIdentifier(ResumeSessionBar.resumeIdentifier)
    }
}

#if DEBUG
#Preview("Accessoire « Reprendre la séance »") {
    TabView {
        Tab("Aujourd'hui", systemImage: "sun.max") {
            Color.clear
        }
        Tab("Séance", systemImage: "dumbbell") {
            Color.clear
        }
    }
    .tabViewBottomAccessory {
        ResumeSessionAccessory(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
    }
}
#endif
