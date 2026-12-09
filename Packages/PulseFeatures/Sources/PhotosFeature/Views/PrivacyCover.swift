import PulseDesignSystem
import SwiftUI

/// Le cache des photos de corps : le papier, opaque sur tout l'écran, et au centre un cadenas cerné d'un halo de trame qui
/// s'éteint vers les bords. Verrouillé, il dit « Photos de corps verrouillées » et propose « Déverrouiller » ; quand l'app n'est
/// simplement plus active (sélecteur d'apps, Face ID en cours), il ne montre que le cadenas, si bien que l'aperçu du sélecteur
/// d'apps ne montre jamais une photo.
struct PrivacyCover: View {
    /// `nil` : pas de bouton (scène inactive, ou écran poussé qui sera fermé).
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
        // Un peu au-dessus du centre, là où le regard tombe.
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

/// Un cadre du contenu du cache, repéré pour le halo : le cadenas (son centre) ou un texte à dégager.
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

/// Le halo du cache : une lumière ronde centrée sur le cadenas. Les points naissent à distance du rond, grossissent puis
/// s'éteignent en cloche vers le papier, et rapetissent jusqu'à disparaître autour du titre et du bouton.
private struct CoverHalo: View {
    /// Le cadenas et les textes à dégager, en points dans l'écran.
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
                // Rien contre le cadenas, puis une montée douce sur 40 pt.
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
    /// Seul l'écran principal propose « Déverrouiller » ; les autres se ferment au reverrouillage.
    let offersUnlock: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // Sous le cache, rien n'est lu par VoiceOver.
            .accessibilityHidden(model.showsCover)
            .overlay {
                if model.showsCover {
                    PrivacyCover(onUnlock: unlockAction, isLocked: model.lockState == .locked,
                                 isAuthenticating: model.isAuthenticating)
                }
            }
            // Chaque couche (écran, feuille, plein écran) relaie la phase : le modèle ignore les doublons.
            .onChange(of: scenePhase, initial: true) { _, phase in model.scenePhaseChanged(phase) }
    }

    private var unlockAction: (() -> Void)? {
        guard offersUnlock, !model.isCovered else { return nil }
        return { Task { await model.unlock() } }
    }
}

extension View {
    /// Pose le cache des photos de corps sur cet écran (ou cette feuille) quand la scène n'est plus active ou que la section est
    /// verrouillée, et relaie la phase de la scène au modèle. À poser sur chaque écran et chaque présentation de la section.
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
