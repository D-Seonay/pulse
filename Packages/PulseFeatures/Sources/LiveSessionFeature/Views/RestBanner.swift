import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le bandeau de repos (spec M4 §15.1) : un anneau et le temps restant, la série suivante, −30 s, +30 s et Passer. Il disparaît
/// à la fin du repos, qui fait vibrer une fois. Le temps est affiché par `Text(timerInterval:)`, l'anneau par une `TimelineView`.
/// Le début et la fin du repos sont annoncés par l'écran (`announcement(for:endReached:in:)`), le bandeau étant lu après la
/// liste. Toucher l'anneau, ou le bouton « agrandir », ouvre le minuteur en plein écran (`RestFullScreen`, issue #184).
struct RestBanner: View {
    let model: LiveSessionModel
    let rest: LiveRest
    /// Assez grand pour un temps en `.title` : le chrono se lit téléphone posé au sol, plein écran coupé (le réglage par défaut).
    @ScaledMetric(relativeTo: .title) private var ringSize: CGFloat = 80
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
            let isOver = context.date >= rest.endsAt
            let secondsLeft = Self.secondsLeft(of: rest, at: context.date)
            ZStack {
                if !isOver { banner(at: context.date) }
                // Hors du `if` : la vue qui voit passer la fin du repos ne disparaît pas avec le bandeau.
                Color.clear
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
                    .onChange(of: isOver) { _, over in
                        if over { model.didReachRestEnd() }
                    }
                    // 3, 2, 1 : un tic par seconde avant la vibration longue.
                    .onChange(of: secondsLeft) { _, seconds in
                        model.restCountdown(secondsLeft: seconds)
                    }
            }
        }
    }

    private func banner(at now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let next = Self.nextSetText(in: model.session) {
                    Text(next)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Self.nextSetSpokenLabel(in: model.session) ?? next)
                }
                Spacer(minLength: 0)
                expandButton
            }
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    ring(at: now)
                    buttons
                }
            } else {
                HStack(spacing: 6) {
                    ring(at: now)
                    buttons
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = UnevenRoundedRectangle(topLeadingRadius: PulseMetrics.radiusSmall,
                                               topTrailingRadius: PulseMetrics.radiusSmall, style: .continuous)
            shape.fill(PulsePalette.surface2)
                .overlay(alignment: .top) { elapsedLine(at: now) }
                .clipShape(shape)
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.restBar)
    }

    /// Le filet du haut du bandeau, qui se vide avec le repos : on voit d'un coup d'œil ce qui reste, même de loin.
    private func elapsedLine(at now: Date) -> some View {
        let fraction = Self.remainingFraction(of: rest, at: now)
        let isEnding = Self.isEnding(rest, at: now)
        return GeometryReader { proxy in
            Rectangle()
                .fill(isEnding ? PulsePalette.signal : PulsePalette.text.opacity(0.7))
                .frame(width: proxy.size.width * fraction, height: 2)
                .pulseAnimation(.linear(duration: 1), value: fraction)
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }

    /// L'anneau ouvre le plein écran : VoiceOver le lit comme un bouton, avec le temps restant.
    private func ring(at now: Date) -> some View {
        Button {
            model.openRestFullScreen()
        } label: {
            RestRing(rest: rest, now: now, diameter: min(ringSize, 160), lineWidth: 4, font: PulseFont.value(.title))
                .contentShape(Circle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(String(localized: "Repos restant", bundle: .module))
        .accessibilityValue(Self.remainingSpokenText(of: rest, at: now))
        .accessibilityHint(Self.expandHint)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier(LiveSessionIdentifiers.restRing)
    }

    /// « Agrandir » : la même ouverture que l'anneau, pour qui ne devine pas qu'il se touche. Le toucher couvre 44 pt, sans
    /// grandir la ligne de la série suivante.
    private var expandButton: some View {
        Button {
            model.openRestFullScreen()
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.9))
        .padding(.vertical, -14)
        .padding(.trailing, -8)
        .accessibilityLabel(Self.expandLabel)
        .accessibilityIdentifier(LiveSessionIdentifiers.restExpand)
    }

    /// Les trois boutons, en colonne aux tailles d'accessibilité pour que chacun garde la largeur de son texte.
    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            button(Self.minus30Title, spoken: Self.minus30Spoken, identifier: LiveSessionIdentifiers.restMinus30) {
                await Self.restMinus30(on: model)
            }
            button(Self.plus30Title, spoken: Self.plus30Spoken, identifier: LiveSessionIdentifiers.restPlus30) {
                await model.restPlus30()
            }
            button(Self.skipTitle, spoken: Self.skipSpoken, identifier: LiveSessionIdentifiers.restSkip, isProminent: true) {
                await Self.skipRest(on: model)
            }
        }
    }

    private func button(_ title: String, spoken: String, identifier: String, isProminent: Bool = false,
                        action: @escaping () async -> Void) -> some View {
        let palette = PulsePalette.accent(for: theme)
        return Button {
            Task { await action() }
        } label: {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(isProminent ? AnyShapeStyle(Color(palette.accent)) : AnyShapeStyle(PulsePalette.surface), in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(LivePressStyle(pressedScale: 0.95))
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - −30 s, Passer

/// Les gestes du bandeau et du plein écran passent par ici : une seule annonce, quelle que soit la vue touchée.
extension RestBanner {
    /// Retire 30 s ; si le repos s'arrête, le bandeau (ou le plein écran) disparaît et l'on dit que c'est fini.
    static func restMinus30(on model: LiveSessionModel) async {
        await model.restMinus30()
        guard model.session.rest == nil else { return }
        PulseAnnouncement.post(restEndedText(next: nextSetSpokenText(in: model.session)))
    }

    /// Passe le repos et le dit : le bandeau (ou le plein écran), qui avait le focus, disparaît.
    static func skipRest(on model: LiveSessionModel) async {
        await model.skipRest()
        guard model.session.rest == nil else { return }
        PulseAnnouncement.post(restSkippedText(next: nextSetSpokenText(in: model.session)))
    }

    static var minus30Title: String { String(localized: "\u{2212}30 s", bundle: .module) }
    static var minus30Spoken: String { String(localized: "Retirer 30 secondes", bundle: .module) }
    static var plus30Title: String { String(localized: "+30 s", bundle: .module) }
    static var plus30Spoken: String { String(localized: "Ajouter 30 secondes", bundle: .module) }
    static var skipTitle: String { String(localized: "Passer", bundle: .module) }
    static var skipSpoken: String { String(localized: "Passer le repos", bundle: .module) }
    /// Le bouton « agrandir » du bandeau.
    nonisolated static var expandLabel: String { String(localized: "Minuteur en plein écran", bundle: .module) }
    /// L'indice de l'anneau du bandeau, qui ouvre le plein écran.
    nonisolated static var expandHint: String { String(localized: "Ouvre le minuteur en plein écran.", bundle: .module) }
}

// MARK: - Textes

/// Une annonce de repos et ce qui l'identifie : un même repos ne s'annonce qu'une fois quand il commence (même après +30 s ou
/// −30 s, qui ne touchent qu'à la fin) et une fois quand il finit.
struct RestAnnouncement: Equatable {
    enum Event: Hashable {
        case started(Date)
        case ended(Date)
    }

    let event: Event
    let text: String
}

extension RestBanner {
    typealias Announcement = RestAnnouncement

    /// L'annonce du repos en cours : « Repos de 1 minute 30 » tant qu'il court, « Repos terminé. Série suivante : … » une fois
    /// sa fin atteinte (`endReached`, le début du repos dont la fin a sonné) ; `nil` sans repos.
    nonisolated static func announcement(for rest: LiveRest?, endReached: Date?, in session: LiveSession) -> Announcement? {
        guard let rest else { return nil }
        if endReached == rest.startedAt {
            return Announcement(event: .ended(rest.startedAt), text: restEndedText(next: nextSetSpokenText(in: session)))
        }
        let seconds = Int(rest.endsAt.timeIntervalSince(rest.startedAt).rounded())
        return Announcement(event: .started(rest.startedAt), text: restStartedText(seconds: seconds))
    }

    /// « Repos de 1 minute 30 ».
    nonisolated static func restStartedText(seconds: Int) -> String {
        String(localized: "Repos de \(PulseSpoken.duration(seconds: seconds))", bundle: .module)
    }

    /// « Repos terminé. Série suivante : Développé couché, série 3 : 70 kilos, 5 répétitions » ; « Repos terminé » quand tout
    /// est validé.
    nonisolated static func restEndedText(next: String?) -> String {
        guard let next else { return String(localized: "Repos terminé", bundle: .module) }
        return String(localized: "Repos terminé. Série suivante : \(next)", bundle: .module)
    }

    /// « Repos passé. Série suivante : … » ; « Repos passé » quand tout est validé.
    nonisolated static func restSkippedText(next: String?) -> String {
        guard let next else { return String(localized: "Repos passé", bundle: .module) }
        return String(localized: "Repos passé. Série suivante : \(next)", bundle: .module)
    }

    /// « 1 minute 30 » : le temps restant, arrondi à la seconde du dessus comme le chrono affiché.
    nonisolated static func remainingSpokenText(of rest: LiveRest, at now: Date) -> String {
        let seconds = Int(max(0, rest.endsAt.timeIntervalSince(now)).rounded(.up))
        return PulseSpoken.duration(seconds: seconds)
    }

    /// « Développé couché, série 3 : 70 kilos, 5 répétitions » : la série suivante dite en mots ; `nil` quand tout est validé.
    nonisolated static func nextSetSpokenText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        let set = exercise.sets[next.setIndex]
        let title = String(localized: "\(exercise.name), série \(next.setIndex + 1)", bundle: .module)
        guard let planned = LiveSetRow.plannedSpokenText(for: set, loadKind: exercise.loadKind,
                                                         tracksDuration: exercise.tracksDuration) else { return title }
        return String(localized: "\(title) : \(planned)", bundle: .module)
    }

    /// « Série suivante : Développé couché, série 3 : 70 kilos, 5 répétitions ».
    nonisolated static func nextSetSpokenLabel(in session: LiveSession) -> String? {
        nextSetSpokenText(in: session).map { String(localized: "Série suivante : \($0)", bundle: .module) }
    }

    /// « Développé couché, série 3 : 70 kg × 5 » : la série non validée qui suit la dernière validée ; `nil` quand tout est
    /// validé.
    nonisolated static func nextSetText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet), let title = nextSetTitle(in: session) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        guard let planned = exercise.plannedText(for: exercise.sets[next.setIndex]) else {
            return title
        }
        return String(localized: "\(title) : \(planned)", bundle: .module)
    }

    /// « 70 kg × 5 »: the next set's planned values on their own; `nil` without values or once every set is checked.
    nonisolated static func nextSetPlannedText(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        let exercise = session.exercises[next.exerciseIndex]
        return exercise.plannedText(for: exercise.sets[next.setIndex])
    }

    /// « Développé couché, série 3 » : la même série suivante, sans ses valeurs prévues, pour le bandeau « Reprendre la
    /// séance » où la place manque ; `nil` quand tout est validé.
    nonisolated static func nextSetTitle(in session: LiveSession) -> String? {
        guard let next = session.nextSet(after: session.lastCheckedSet) else { return nil }
        return String(localized: "\(session.exercises[next.exerciseIndex].name), série \(next.setIndex + 1)", bundle: .module)
    }

    /// Les secondes qui restent, arrondies au-dessus comme le chrono affiché.
    nonisolated static func secondsLeft(of rest: LiveRest, at now: Date) -> Int {
        Int(max(0, rest.endsAt.timeIntervalSince(now)).rounded(.up))
    }

    /// Vrai dans les 5 dernières secondes du repos.
    nonisolated static func isEnding(_ rest: LiveRest, at now: Date) -> Bool {
        let seconds = secondsLeft(of: rest, at: now)
        return seconds > 0 && seconds <= 5
    }

    /// La part du repos qui reste, de 1 à 0. +30 s allonge la durée de référence, la fin seule bougeant.
    nonisolated static func remainingFraction(of rest: LiveRest, at now: Date) -> Double {
        let total = rest.endsAt.timeIntervalSince(rest.startedAt)
        guard total > 0 else { return 0 }
        return min(1, max(0, rest.endsAt.timeIntervalSince(now) / total))
    }
}
