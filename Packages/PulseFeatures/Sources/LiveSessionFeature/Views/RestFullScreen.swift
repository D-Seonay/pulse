import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le minuteur de repos en plein écran (issue #184), pour le lire de loin, téléphone posé au sol ou sur un banc : un très grand
/// anneau et le temps restant (`RestRing`, le même que le bandeau), la série suivante, et de gros boutons −30 s, +30 s et
/// Passer, qui passent par les mêmes gestes que le bandeau. Noir pur, comme la séance (spec M4 §14.2).
///
/// Il se ferme par ✕, en glissant vers le bas, par le geste d'échappement de VoiceOver, et tout seul à la fin du repos, après la
/// vibration (`LiveSessionModel.didReachRestEnd`). De son apparition à sa disparition, l'écran reste allumé et le paysage est
/// permis (`RestScreenControl`). Il ne poste aucune annonce de début ou de fin : l'écran de séance, resté dessous, les poste une fois.
struct RestFullScreen: View {
    let model: LiveSessionModel
    @State private var dragOffset: CGFloat = 0
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    /// Le glissement vers le bas qui ferme l'écran, en points.
    static let dismissDistance: CGFloat = 120

    var body: some View {
        ZStack(alignment: .topLeading) {
            PulsePalette.liveBackground.ignoresSafeArea()
            if let rest = model.session.rest {
                TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
                    let isOver = context.date >= rest.endsAt
                    content(rest: rest, now: context.date)
                        // Le bandeau, couvert, peut ne plus se redessiner : le plein écran mène aussi le compte à rebours et la
                        // fin du repos. Le modèle ne vibre qu'une fois par seconde et par repos.
                        .onChange(of: isOver, initial: true) { _, over in
                            if over { model.didReachRestEnd() }
                        }
                        .onChange(of: RestBanner.secondsLeft(of: rest, at: context.date)) { _, seconds in
                            model.restCountdown(secondsLeft: seconds)
                        }
                }
            }
            grabber
            closeButton
        }
        .offset(y: dragOffset)
        .gesture(dismissDrag)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.restFullScreen)
        .accessibilityAction(.escape) { close() }
        // La veille et l'orientation suivent le plein écran affiché, pas la demande du modèle.
        .onAppear {
            model.restFullScreenDidAppear()
            // La demande est retombée pendant l'animation d'ouverture (fin du repos) : on repart aussitôt.
            if !model.isRestFullScreen { dismiss() }
        }
        // Une fermeture demandée par le modèle que SwiftUI aurait perdue pendant une animation : la vue se ferme elle-même.
        .onChange(of: model.isRestFullScreen) { _, requested in
            if !requested { dismiss() }
        }
        .onDisappear { model.restFullScreenDidDisappear() }
        .preferredColorScheme(.dark)
    }

    // MARK: Mise en page

    /// En portrait, l'anneau, la série suivante puis les boutons en colonne ; téléphone à l'horizontale (plus large que haut),
    /// l'anneau à gauche et le reste à droite. Le tout est centré sur la hauteur ; aux grandes tailles de texte, la page défile
    /// plutôt que de rogner.
    private func content(rest: LiveRest, now: Date) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            ScrollView {
                Group {
                    if size.width > size.height {
                        HStack(spacing: 32) {
                            ring(rest: rest, now: now, diameter: max(120, min(size.height - 32, size.width * 0.45)))
                            VStack(spacing: PulseSpacing.xl) {
                                nextSet
                                buttons
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.vertical, PulseSpacing.lg)
                    } else {
                        VStack(spacing: 32) {
                            ring(rest: rest, now: now, diameter: portraitDiameter(in: size))
                            nextSet
                            buttons
                        }
                        .padding(.top, 64)
                        .padding(.bottom, PulseSpacing.lg)
                    }
                }
                .padding(.horizontal, PulseSpacing.xl)
                .frame(minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// Le plus grand anneau qui laisse la place à la série suivante et aux boutons, moindre quand les boutons s'empilent.
    private func portraitDiameter(in size: CGSize) -> CGFloat {
        let share: CGFloat = typeSize.isAccessibilitySize ? 0.36 : 0.5
        return max(160, min(size.width - 48, size.height * share))
    }

    private func ring(rest: LiveRest, now: Date, diameter: CGFloat) -> some View {
        RestRing(rest: rest, now: now, diameter: diameter, lineWidth: max(8, diameter * 0.035),
                 font: PulseFont.value(size: diameter * 0.28, weight: .semibold))
    }

    /// « SÉRIE SUIVANTE », « Développé couché, série 3 », then « 70 kg × 5 » large, on one line: what you read from afar to
    /// load the bar. VoiceOver says it all in words.
    @ViewBuilder
    private var nextSet: some View {
        if let title = RestBanner.nextSetTitle(in: model.session) {
            VStack(spacing: PulseSpacing.sm) {
                Text(String(localized: "Série suivante", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let planned = RestBanner.nextSetPlannedText(in: model.session) {
                    Text(planned)
                        .font(PulseFont.value(.largeTitle, weight: .bold))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(RestBanner.nextSetSpokenLabel(in: model.session) ?? title)
        }
    }

    // MARK: Boutons

    /// Côte à côte s'ils tiennent, en colonne sinon, et toujours en colonne aux tailles d'accessibilité.
    @ViewBuilder
    private var buttons: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: PulseSpacing.md) { buttonRow }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PulseSpacing.md) { buttonRow }
                VStack(spacing: PulseSpacing.md) { buttonRow }
            }
        }
    }

    @ViewBuilder
    private var buttonRow: some View {
        button(RestBanner.minus30Title, spoken: RestBanner.minus30Spoken,
               identifier: LiveSessionIdentifiers.restFullScreenMinus30) { await RestBanner.restMinus30(on: model) }
        button(RestBanner.plus30Title, spoken: RestBanner.plus30Spoken,
               identifier: LiveSessionIdentifiers.restFullScreenPlus30) { await model.restPlus30() }
        button(RestBanner.skipTitle, spoken: RestBanner.skipSpoken, identifier: LiveSessionIdentifiers.restFullScreenSkip,
               isProminent: true) { await RestBanner.skipRest(on: model) }
    }

    private func button(_ title: String, spoken: String, identifier: String, isProminent: Bool = false,
                        action: @escaping () async -> Void) -> some View {
        let palette = PulsePalette.accent(for: theme)
        return Button {
            Task { await action() }
        } label: {
            Text(title)
                .font(.title2.weight(.bold))
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, PulseSpacing.lg)
                .frame(maxWidth: .infinity, minHeight: PulseMetrics.heroControl)
                .background(isProminent ? AnyShapeStyle(Color(palette.accent)) : AnyShapeStyle(PulsePalette.surface2),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Fermer

    private var closeButton: some View {
        Button {
            close()
        } label: {
            Image(systemName: "xmark")
                .font(.title3.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .frame(width: 48, height: 48)
                .background(PulsePalette.surface2, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.9))
        .padding(PulseSpacing.lg)
        .accessibilityLabel(Self.closeLabel)
        .accessibilityIdentifier(LiveSessionIdentifiers.restFullScreenClose)
    }

    /// La poignée du haut, qui dit qu'on peut glisser vers le bas pour revenir à la séance.
    private var grabber: some View {
        Capsule()
            .fill(PulsePalette.text2.opacity(0.5))
            .frame(width: 40, height: 5)
            .padding(.top, PulseSpacing.sm)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    /// Le plein écran suit le doigt vers le bas ; au-delà de `dismissDistance` (ou lancé), il se ferme, sinon il revient.
    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                dragOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                let isDownward = value.translation.height > abs(value.translation.width)
                if isDownward, max(value.translation.height, value.predictedEndTranslation.height) > Self.dismissDistance {
                    close()
                } else {
                    PulseMotion.perform(.spring(response: 0.3, dampingFraction: 0.8), reduceMotion: reduceMotion) {
                        dragOffset = 0
                    }
                }
            }
    }

    /// ✕, glissement et échappement ferment toujours : la demande retombe, et `dismiss()` ferme la vue même si le modèle
    /// n'en demandait déjà plus.
    private func close() {
        model.closeRestFullScreen()
        dismiss()
    }

    /// « Revenir à la séance ».
    nonisolated static var closeLabel: String {
        String(localized: "Revenir à la séance", bundle: .module)
    }
}

extension View {
    /// Le minuteur de repos en plein écran sur iPhone ; la feuille du Mac, où les tests tournent, n'a pas de plein écran.
    func restFullScreenCover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }
}
