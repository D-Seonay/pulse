import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The « Séance du jour » card: strength (adjusted, planned or restored), mobility or rest by choice, run, rest
/// or no program; or, once the session has started, its recap or the session in progress. The main action (« Démarrer »,
/// « 20 min de mobilité », « Démarrer la course », « Reprendre la séance ») is not in the card: the Today tab docks it at
/// the bottom of the screen (`TodayPrimaryAction`). While the check-in is pending, nothing is docked: the card then keeps it
/// as a secondary button, under the check-in, which stays the main action.
struct SessionCard: View {
    let model: TodayModel
    /// Opens the « Pourquoi » screen.
    let onWhy: () -> Void
    /// Reopens the session in progress.
    let onResume: () -> Void
    /// Starts the card's run.
    var onStartRun: (RunLaunch) -> Void = { _ in }
    /// Without a program: opens the Session tab, where routines are created.
    var onCreateRoutine: () -> Void = {}
    /// « Démarrer sans check-in »: starts the planned session while today's check-in is pending.
    var onStartWithoutCheckIn: () -> Void = {}
    /// The plan changed (session caught up): the app rereads what depends on it, as when a day is moved in Planning.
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

    /// True when the Today tab docks the main action at the bottom: the card does not repeat it.
    private var isDocked: Bool {
        model.primaryAction != nil
    }

    /// « Reprendre la séance » in the card, only when nothing is docked. A typed property rather than a ternary: the
    /// Release compiler fails on the latter with a closure (see PlanningView, 969406b).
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

    // MARK: - Before the first read

    /// The program is not read yet: the card says so, like the recovery card, rather than inviting someone who already has
    /// a routine to create one.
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

    /// The check-in stays the main action, above; this secondary button starts the planned session as is, like
    /// the Session tab, for whoever does not want to answer the three questions this morning.
    private var startWithoutCheckIn: some View {
        Button(action: onStartWithoutCheckIn) {
            Label(String(localized: "Démarrer sans check-in", bundle: .module), systemImage: "play.fill")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityIdentifier(TodayIdentifiers.sessionStartWithoutCheckIn)
        .accessibilityHint(String(localized: "Lance la séance prévue, sans l'ajuster à ta récupération", bundle: .module))
    }

    // MARK: - Mobility or rest

    /// Choosing rest means doing nothing: no button, nothing is recorded. « 20 min de mobilité » is docked at the bottom.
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

    // MARK: - Run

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
            // While the check-in is pending: the run starts from the card, as secondary. Otherwise, it is docked at the bottom.
            Button { onStartRun(card.launch) } label: {
                Label(String(localized: "Démarrer la course", bundle: .module), systemImage: "figure.run")
            }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(TodayIdentifiers.runStart)
        }
    }

    // MARK: - Rest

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

    /// « Prochaine séance : Pull, demain » for the next day, « Prochaine séance : Pull, mercredi » beyond, like the Session tab and
    /// Planning.
    static func nextSessionText(_ next: NextSession, today: Weekday?) -> String {
        let isTomorrow = today.map { (next.weekday.index - $0.index + Weekday.allCases.count) % Weekday.allCases.count == 1 }
        let when = isTomorrow == true ? String(localized: "demain", bundle: .module) : next.weekday.todayName
        return String(localized: "Prochaine séance : \(next.day.name), \(when)", bundle: .module)
    }

    // MARK: - No program

    /// No dead end: the card leads to the Session tab, where routines are created.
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
    /// The day spelled out in lowercase, for a sentence: « mercredi ».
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
