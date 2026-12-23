import PulseDesignSystem
import SwiftUI

/// The body photo cover: the paper, opaque over the whole screen, and in the center a padlock ringed by a halftone halo that
/// fades toward the edges. Locked, it says « Photos de corps verrouillées » and offers « Déverrouiller »; when the app is
/// simply no longer active (app switcher, Face ID in progress), it only shows the padlock, so the app switcher
/// preview never shows a photo.
struct PrivacyCover: View {
    /// `nil`: no button (inactive scene, or a pushed screen that will be closed).
    var onUnlock: (() -> Void)?
    var isLocked = true
    var isAuthenticating = false

    var body: some View {
        VStack(spacing: 16) {
            IconChip(systemName: "lock.fill", tone: .inverted, size: 56)
                .anchorPreference(key: CoverMarksKey.self, value: .bounds) { [CoverMark(anchor: $0, isLock: true)] }
            if isLocked {
                Text(PhotoText.lockedTitle)
                    .font(PulseFont.title(.title3, weight: .semibold))
                    .foregroundStyle(PulsePalette.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .coverClearing()
                if let onUnlock {
                    Button(PhotoText.unlock, action: onUnlock)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isAuthenticating)
                        .coverClearing()
                }
            }
        }
        .padding(.horizontal, PulseMetrics.spacing * 2)
        // A bit above the center, where the eye lands.
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .backgroundPreferenceValue(CoverMarksKey.self) { marks in
            GeometryReader { proxy in
                CoverHalo(lock: marks.first(where: \.isLock).map { proxy[$0.anchor] } ?? .zero,
                          clearings: marks.filter { !$0.isLock }.map { proxy[$0.anchor] })
            }
        }
        .background(PulsePalette.page)
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
    }
}

/// A frame of the cover content, tracked for the halo: the padlock (its center) or a text to clear.
private struct CoverMark {
    let anchor: Anchor<CGRect>
    let isLock: Bool
}

private struct CoverMarksKey: PreferenceKey {
    static let defaultValue: [CoverMark] = []

    static func reduce(value: inout [CoverMark], nextValue: () -> [CoverMark]) {
        value += nextValue()
    }
}

private extension View {
    func coverClearing() -> some View {
        anchorPreference(key: CoverMarksKey.self, value: .bounds) { [CoverMark(anchor: $0, isLock: false)] }
    }
}

/// The cover halo: a round light centered on the padlock. The dots start at a distance from the circle, grow, then
/// fade out in a bell shape toward the paper, and shrink until they disappear around the title and the button.
private struct CoverHalo: View {
    /// The padlock and the texts to clear, in points on the screen.
    let lock: CGRect
    let clearings: [CGRect]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let center = CGPoint(x: lock.midX, y: lock.midY)
            let inner = Double(max(lock.width, lock.height)) / 2
            HalftoneField(spacing: 7.5, maxRadius: 2.1, color: PulsePalette.ink.opacity(0.5)) { [size, center, inner, clearings] point in
                let position = CGPoint(x: point.x * size.width, y: point.y * size.height)
                let dx = Double(position.x - center.x)
                let dy = Double(position.y - center.y)
                let radius = (dx * dx + dy * dy).squareRoot()
                // Nothing against the padlock, then a soft ramp over 40 pt.
                let ramp = min(max((radius - inner - 14) / 40, 0), 1)
                let rise = ramp * ramp * (3 - 2 * ramp)
                let peak = inner + 44
                let fade = radius <= peak ? 1 : exp(-((radius - peak) * (radius - peak)) / (2 * 78 * 78))
                return 0.75 * rise * fade * Halftone.clearance(at: position, around: clearings, margin: 10, feather: 30)
            }
        }
        .opacity(lock == .zero ? 0 : 1)
    }
}

private struct BodyPhotoPrivacy: ViewModifier {
    let model: BodyPhotosModel
    /// Only the main screen offers « Déverrouiller »; the others close on relock.
    let offersUnlock: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // Under the cover, VoiceOver reads nothing.
            .accessibilityHidden(model.showsCover)
            .overlay {
                if model.showsCover {
                    PrivacyCover(onUnlock: unlockAction, isLocked: model.lockState == .locked,
                                 isAuthenticating: model.isAuthenticating)
                }
            }
            // Each layer (screen, sheet, full screen) relays the phase: the model ignores duplicates.
            .onChange(of: scenePhase, initial: true) { _, phase in model.scenePhaseChanged(phase) }
    }

    private var unlockAction: (() -> Void)? {
        guard offersUnlock, !model.isCovered else { return nil }
        return { Task { await model.unlock() } }
    }
}

extension View {
    /// Puts the body photo cover on this screen (or this sheet) when the scene is no longer active or the section is
    /// locked, and relays the scene phase to the model. To set on every screen and every presentation of the section.
    func bodyPhotoPrivacy(_ model: BodyPhotosModel, offersUnlock: Bool = false) -> some View {
        modifier(BodyPhotoPrivacy(model: model, offersUnlock: offersUnlock))
    }
}

#if DEBUG
#Preview("Cache, verrouillé") {
    PrivacyCover(onUnlock: {})
}

#Preview("Cache, verrouillé, accessibilité 3") {
    PrivacyCover(onUnlock: {})
        .dynamicTypeSize(.accessibility3)
}

#Preview("Cache, app inactive") {
    PrivacyCover(isLocked: false)
}

#Preview("Cache, verrouillé, sombre") {
    PrivacyCover(onUnlock: {})
        .preferredColorScheme(.dark)
}
#endif
