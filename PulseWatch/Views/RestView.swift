import PulseWatchLink
import SwiftUI

/// Le repos (spec V2c §4.3) : l'anneau et le temps restant, comptés par le système depuis la date de fin, la série suivante,
/// −30 / Passer / +30 et la FC. Écran toujours allumé : « Repos » et l'heure de fin (« fin à 18:42 »), sans secondes qui défilent.
struct RestView: View {
    let model: WatchSessionModel

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        if let state = model.state, let rest = state.rest {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if isLuminanceReduced {
                        RestEndTime(rest: rest)
                    } else {
                        RestCountdown(rest: rest)
                    }
                    NextSetView(nextSet: rest.nextSet)
                    if !isLuminanceReduced {
                        RestControls(model: model)
                        SessionStatusView(model: model)
                        SessionFooter(heartRate: model.heartRate, startedAt: nil)
                    }
                }
            }
        }
    }
}

/// « Repos ◯ 1:42 » ; aux tailles d'accessibilité, le temps passe sous le titre.
private struct RestCountdown: View {
    let rest: WatchRest

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 6))
        layout {
            Text(WatchSessionText.rest)
                .font(.headline)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: 6) {
                RestRing(rest: rest)
                Text(timerInterval: rest.interval, countsDown: true)
                    .font(.title3.weight(.semibold).monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .modifier(RestSpokenLabel(rest: rest))
        .accessibilityIdentifier(WatchAccessibilityID.restTimer)
    }
}

/// L'anneau du repos. Avec « Réduire les animations », il ne glisse plus : il se met à jour par paliers de 10 secondes.
private struct RestRing: View {
    private static let reducedMotionStep: TimeInterval = 10

    let rest: WatchRest

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                TimelineView(.periodic(from: rest.startedAt, by: Self.reducedMotionStep)) { context in
                    Gauge(value: rest.remainingFraction(at: context.date)) { EmptyView() }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .transaction { $0.animation = nil }
                }
            } else {
                ProgressView(timerInterval: rest.interval, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
            }
        }
        .tint(.accentColor)
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// « Repos », « fin à 18:42 » : l'écran toujours allumé ne fait pas défiler les secondes.
private struct RestEndTime: View {
    let rest: WatchRest

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(WatchSessionText.rest)
                .font(.headline)
            Text(WatchSessionText.restEndsAt(rest.endsAt))
                .font(.title3.weight(.semibold))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(WatchAccessibilityID.restTimer)
    }
}

/// « Ensuite » et la série suivante, telle que l'iPhone l'écrit.
private struct NextSetView: View {
    let nextSet: String?

    var body: some View {
        if let nextSet {
            VStack(alignment: .leading, spacing: 2) {
                Text(WatchSessionText.next)
                    .font(.footnote)
                    .foregroundStyle(WatchStyle.secondary)
                Text(nextSet)
                    .font(.body)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

/// −30 / Passer / +30, grisés hors de portée ou pendant un envoi ; en colonne et en pleine largeur aux tailles d'accessibilité.
private struct RestControls: View {
    let model: WatchSessionModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 4))
        layout {
            control(WatchSessionText.minus30, spoken: WatchSessionText.spokenMinus30) { await model.restMinus30() }
            control(WatchSessionText.skip, spoken: WatchSessionText.spokenSkip) { await model.skipRest() }
                .accessibilityIdentifier(WatchAccessibilityID.skip)
            control(WatchSessionText.plus30, spoken: WatchSessionText.spokenPlus30) { await model.restPlus30() }
        }
        .buttonStyle(.bordered)
        .disabled(!model.canSendCommands)
    }

    private func control(_ title: String, spoken: String, action: @escaping @MainActor () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(spoken)
    }
}

/// « Repos, 1 minute 42 restantes ». Avec VoiceOver, l'étiquette suit le temps restant seconde par seconde ; sans VoiceOver,
/// aucune mise à jour de plus.
private struct RestSpokenLabel: ViewModifier {
    let rest: WatchRest

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        if voiceOver {
            TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
                content.accessibilityLabel(WatchSessionText.spokenRest(remaining: rest.endsAt.timeIntervalSince(context.date)))
            }
        } else {
            content.accessibilityLabel(WatchSessionText.spokenRest(remaining: rest.endsAt.timeIntervalSinceNow))
        }
    }
}

extension WatchRest {
    /// Du début à la fin du repos ; une fin déjà avancée avant le début (−30 répétés) donne un intervalle vide.
    var interval: ClosedRange<Date> { startedAt...max(startedAt, endsAt) }

    /// La part du repos qui reste, de 1 à 0.
    func remainingFraction(at date: Date) -> Double {
        let total = endsAt.timeIntervalSince(startedAt)
        guard total > 0 else { return 0 }
        return min(1, max(0, endsAt.timeIntervalSince(date) / total))
    }
}

#if DEBUG
#Preview("Repos") {
    WatchPreview(.rest) { RestView(model: $0) }
}

#Preview("Repos, texte le plus grand") {
    WatchPreview(.rest) { RestView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Repos, toujours allumé") {
    WatchPreview(.rest) { RestView(model: $0) }
        .environment(\.isLuminanceReduced, true)
}

#Preview("Repos, iPhone injoignable") {
    WatchPreview(.restUnreachable) { RestView(model: $0) }
}
#endif
