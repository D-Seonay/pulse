import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// L'anneau du repos et le temps restant, partagés par le bandeau (petit) et le plein écran (grand, issue #184). L'anneau se
/// vide avec le repos, en dégradé d'accent ; les 5 dernières secondes passent au signal et l'anneau bat à chaque seconde, sauf
/// avec « Réduire les animations ». Les calculs sont ceux de `RestBanner` (`remainingFraction`, `isEnding`, `secondsLeft`).
/// VoiceOver lit un seul élément : « Repos restant », et le temps en mots.
struct RestRing: View {
    let rest: LiveRest
    let now: Date
    let diameter: CGFloat
    let lineWidth: CGFloat
    /// La police du temps restant : `PulseFont.value`, réduite au besoin pour tenir dans l'anneau.
    let font: Font
    @Environment(\.pulseTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        let fraction = RestBanner.remainingFraction(of: rest, at: now)
        // Les dernières secondes passent au signal, la seule couleur de l'app, et l'anneau bat à chaque seconde.
        let isEnding = RestBanner.isEnding(rest, at: now)
        let stroke = isEnding ? AnyShapeStyle(PulsePalette.signal)
            : AnyShapeStyle(AngularGradient(colors: [Color(palette.accent), Color(palette.accent2)], center: .center))
        ZStack {
            Circle().stroke(PulsePalette.line, lineWidth: lineWidth).accessibilityHidden(true)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(stroke, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .shadow(color: (isEnding ? PulsePalette.signal : Color(palette.accent2)).opacity(0.6), radius: lineWidth)
                .rotationEffect(.degrees(-90))
                .pulseAnimation(.linear(duration: 1), value: fraction)
                .accessibilityHidden(true)
            Text(timerInterval: rest.startedAt...rest.endsAt, pauseTime: nil, countsDown: true, showsHours: false)
                .font(font)
                .foregroundStyle(isEnding ? PulsePalette.signal : PulsePalette.text)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(lineWidth + 2)
        }
        .frame(width: diameter, height: diameter)
        .phaseAnimator([false, true], trigger: isEnding ? RestBanner.secondsLeft(of: rest, at: now) : 0) { view, phase in
            view.scaleEffect(phase && isEnding && !reduceMotion ? 1.08 : 1)
        } animation: { phase in
            phase ? .spring(response: 0.18, dampingFraction: 0.5) : .easeOut(duration: 0.35)
        }
        .pulseAnimation(.easeInOut(duration: 0.3), value: isEnding)
        // Le temps restant dit en mots, une fois par seconde : « 1 minute 30 ».
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Repos restant", bundle: .module))
        .accessibilityValue(RestBanner.remainingSpokenText(of: rest, at: now))
        .accessibilityAddTraits(.updatesFrequently)
    }
}
