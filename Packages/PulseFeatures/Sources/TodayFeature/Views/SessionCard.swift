import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La carte « Séance du jour » : musculation (ajustée, prévue ou rétablie), mobilité ou repos au choix, course, repos
/// ou aucun programme ; ou, une fois la séance lancée, son bilan ou la séance en cours. L'action principale (« Démarrer »,
/// « 20 min de mobilité », « Démarrer la course », « Reprendre la séance ») n'est pas dans la carte : l'accueil l'ancre en
/// bas de l'écran (`TodayPrimaryAction`). Tant que le check-in attend, rien n'est ancré : la carte la garde alors en bouton
/// secondaire, sous le check-in qui reste l'action principale.
struct SessionCard: View {
    let model: TodayModel
    /// Ouvre l'écran « Pourquoi ».
    let onWhy: () -> Void
    /// Rouvre la séance en cours.
    let onResume: () -> Void
    /// Lance la course de la carte.
    var onStartRun: (RunLaunch) -> Void = { _ in }
    /// Sans programme : ouvre l'onglet Séance, où se créent les routines.
    var onCreateRoutine: () -> Void = {}
    /// « Démarrer sans check-in » : lance la séance prévue tant que le check-in du jour attend.
    var onStartWithoutCheckIn: () -> Void = {}
    /// Le plan a changé (séance rattrapée) : l'app relit ce qui en dépend, comme au déplacement d'un jour du Planning.
    var onPlanChanged: () -> Void = {}

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                if let prompt = model.catchUpPrompt {
                    CatchUpPrompt(content: prompt, error: model.catchUpError, isBusy: model.isCatchingUp, onAccept: acceptCatchUp,
                                  onKeep: model.keepPlannedSession)
                }
                if model.showsPause, let pause = model.pause {
                    PauseSessionContent(pause: pause, now: model.environment.now(), calendar: model.environment.calendar,
                                        error: model.pauseCard.error, isBusy: model.pauseCard.isEnding,
                                        onResume: endPauseAction)
                } else {
                    cardContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var cardContent: some View {
        switch model.card {
        case .loading: loading
        case .strength(let card):
            StrengthSessionCard(
                card: card, onWhy: onWhy,
                onOrigin: { choose(original: card.badge == .adjusted) })
            if model.canStartWithoutCheckIn { startWithoutCheckIn }
        case .mobilityOrRest(let dayName): mobilityOrRest(dayName)
        case .run(let card): run(card)
        case .rest(let next, let suggestsMobility): rest(next, suggestsMobility: suggestsMobility)
        case .noProgram: noProgram
        case .done(let card): DoneSessionCard(card: card)
        case .inProgress(let title): ResumeSessionCard(title: title, onResume: resumeInCard)
        }
    }

    /// The « Reprendre aujourd'hui » action, only when the screen can end the break. A typed property rather than a ternary on a
    /// method reference: the Release compiler fails on the latter (see PlanningView, 969406b).
    private var endPauseAction: (() -> Void)? {
        guard model.canEndPause else { return nil }
        return { endPause() }
    }

    private func endPause() {
        Task {
            if await model.endPause() { onPlanChanged() }
        }
    }

    /// Vrai quand l'accueil ancre l'action principale en bas : la carte ne la répète pas.
    private var isDocked: Bool {
        model.primaryAction != nil
    }

    /// « Reprendre la séance » dans la carte, seulement quand rien n'est ancré. Propriété typée plutôt qu'un ternaire : le
    /// compilateur Release échoue sur ce dernier avec une fermeture (voir PlanningView, 969406b).
    private var resumeInCard: (() -> Void)? {
        guard !isDocked else { return nil }
        return onResume
    }

    private func acceptCatchUp() {
        Task {
            if await model.acceptCatchUp() { onPlanChanged() }
        }
    }

    private func choose(original: Bool) {
        Task { await model.chooseOriginalSession(original) }
    }

    // MARK: - Avant la première lecture

    /// Le programme n'est pas encore lu : la carte le dit, comme la carte de récupération, plutôt que d'inviter à créer une
    /// routine quelqu'un qui en a déjà.
    @ViewBuilder
    private var loading: some View {
        Text(String(localized: "Séance du jour", bundle: .module))
            .pulseEyebrow()
            .accessibilityAddTraits(.isHeader)
        HStack(spacing: PulseSpacing.sm) {
            ProgressView()
            detail(String(localized: "Lecture de ton programme…", bundle: .module))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Sans check-in

    /// Le check-in reste l'action principale, au-dessus ; ce bouton secondaire lance la séance prévue telle quelle, comme
    /// l'onglet Séance, pour qui ne veut pas répondre aux trois questions ce matin.
    private var startWithoutCheckIn: some View {
        Button(action: onStartWithoutCheckIn) {
            Label(String(localized: "Démarrer sans check-in", bundle: .module), systemImage: "play.fill")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityIdentifier(TodayIdentifiers.sessionStartWithoutCheckIn)
        .accessibilityHint(String(localized: "Lance la séance prévue, sans l'ajuster à ta récupération", bundle: .module))
    }

    // MARK: - Mobilité ou repos

    /// Choisir le repos, c'est ne rien faire : aucun bouton, rien n'est enregistré. « 20 min de mobilité » est ancré en bas.
    @ViewBuilder
    private func mobilityOrRest(_ dayName: String) -> some View {
        SessionCardHeader(title: dayName, badge: .adjusted)
        detail(String(localized: "Ton corps a besoin de récupérer : 20 min de mobilité ou repos complet, au choix.", bundle: .module))
        if !isDocked {
            Button(String(localized: "20 min de mobilité", bundle: .module), action: model.startMobility)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.sessionStart)
        }
        Button(String(localized: "Rétablir la séance d'origine", bundle: .module)) { choose(original: true) }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(TodayIdentifiers.sessionOrigin)
    }

    // MARK: - Course

    @ViewBuilder
    private func run(_ card: RunCard) -> some View {
        SessionCardHeader(title: card.title, runIcon: true)
        if let target = card.target {
            detail(target)
                .accessibilityLabel(card.targetSpoken ?? target)
        }
        if let pace = card.pace {
            detail(pace)
                .monospacedDigit()
                .accessibilityLabel(card.paceSpoken ?? pace)
                .accessibilityIdentifier(TodayIdentifiers.runPace)
        }
        if let suggestion = card.suggestion {
            Text(suggestion)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
        }
        if card.isDone {
            detail(String(localized: "Course faite aujourd'hui.", bundle: .module))
        } else if !isDocked {
            // Tant que le check-in attend : la course part de la carte, en secondaire. Sinon, elle est ancrée en bas.
            Button { onStartRun(card.launch) } label: {
                Label(String(localized: "Démarrer la course", bundle: .module), systemImage: "figure.run")
            }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(TodayIdentifiers.runStart)
        }
    }

    // MARK: - Repos

    @ViewBuilder
    private func rest(_ next: NextSession?, suggestsMobility: Bool) -> some View {
        SessionCardHeader(title: String(localized: "Repos", bundle: .module))
        detail(next.map { Self.nextSessionText($0, today: model.weekday) }
            ?? String(localized: "Aucune autre séance prévue cette semaine.", bundle: .module))
        if suggestsMobility {
            detail(String(localized: "Score sous 65 : 20 min de mobilité t'aideront à récupérer.", bundle: .module))
            Button(String(localized: "20 min de mobilité", bundle: .module), action: model.startMobility)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.sessionStart)
        }
    }

    /// « Prochaine séance : Pull, demain » le lendemain, « Prochaine séance : Pull, mercredi » au-delà, comme l'onglet Séance et
    /// le Planning.
    static func nextSessionText(_ next: NextSession, today: Weekday?) -> String {
        let isTomorrow = today.map { (next.weekday.index - $0.index + Weekday.allCases.count) % Weekday.allCases.count == 1 }
        let when = isTomorrow == true ? String(localized: "demain", bundle: .module) : next.weekday.todayName
        return String(localized: "Prochaine séance : \(next.day.name), \(when)", bundle: .module)
    }

    // MARK: - Sans programme

    /// Pas de cul-de-sac : la carte mène à l'onglet Séance, où se créent les routines.
    @ViewBuilder
    private var noProgram: some View {
        SessionCardHeader(title: String(localized: "Aucune séance prévue", bundle: .module))
        detail(String(localized: "Crée une routine dans l'onglet Séance : tu pourras la lancer d'ici.", bundle: .module))
        Button(action: onCreateRoutine) {
            Label(String(localized: "Créer une routine", bundle: .module), systemImage: "plus")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityIdentifier(TodayIdentifiers.createRoutine)
        .accessibilityHint(String(localized: "Ouvre l'onglet Séance", bundle: .module))
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text2)
    }
}

extension Weekday {
    /// Le jour en toutes lettres et en minuscules, pour une phrase : « mercredi ».
    var todayName: String {
        switch self {
        case .monday: String(localized: "lundi", bundle: .module)
        case .tuesday: String(localized: "mardi", bundle: .module)
        case .wednesday: String(localized: "mercredi", bundle: .module)
        case .thursday: String(localized: "jeudi", bundle: .module)
        case .friday: String(localized: "vendredi", bundle: .module)
        case .saturday: String(localized: "samedi", bundle: .module)
        case .sunday: String(localized: "dimanche", bundle: .module)
        }
    }
}
