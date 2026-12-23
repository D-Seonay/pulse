import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Everything the « Pourquoi » screen says: the night's reading in French, one line per adjustment, the score signals with
/// the formula at the applied weights, the category rule and the buttons. A pure function, without view or clock.
struct WhyContent: Equatable, Sendable {
    /// An adjustment: the pill (« −4 », « 7,5 »), its title and, if any, what it changes in practice.
    struct Change: Equatable, Sendable {
        var pill: String
        var title: String
        var detail: String?
        /// The detail as VoiceOver says it when it differs from the displayed one (« 2 minutes 45 au lieu de 2 minutes … »).
        var spokenDetail: String?
        /// The title as VoiceOver says it when it differs from the displayed one (a pace range spelled out).
        var spokenTitle: String?

        /// « Titre, détail »: the row read in one go, the pill mute.
        var accessibilityLabel: String {
            let title = spokenTitle ?? title
            guard let detail = spokenDetail ?? detail else { return title }
            return String(localized: "\(title), \(detail)", bundle: .module)
        }
    }

    /// A score signal and its 0 to 100 value: a night measure, or a check-in answer.
    struct Signal: Equatable, Sendable {
        var title: String
        var score: Int
        /// The title as VoiceOver says it when it differs from the displayed one (« Fréquence cardiaque au repos » for « FC au repos »).
        var spokenTitle: String?

        /// « Sommeil, 56 sur 100 ».
        var accessibilityLabel: String {
            String(localized: "\(spokenTitle ?? title), \(PulseSpoken.outOf(score, 100))", bundle: .module)
        }
    }

    /// Where the card's session stands: to start, in progress (the button resumes it) or done (no more button or day's loads).
    enum Progress: Equatable, Sendable {
        case toStart, inProgress, done
    }

    enum Action: Equatable, Sendable {
        case startSession, startMobility, resumeSession

        var title: String {
            switch self {
            case .startSession: String(localized: "Valider et démarrer", bundle: .module)
            case .startMobility: String(localized: "Démarrer 20 min de mobilité", bundle: .module)
            case .resumeSession: String(localized: "Reprendre la séance", bundle: .module)
            }
        }
    }

    var reading: String
    /// The reading with units spelled out, for VoiceOver.
    var spokenReading: String
    var changes: [Change]
    var signals: [Signal]
    var formula: String
    /// What the calculation took into account: nights of the HRV baseline, origin of the resting heart rate, sleep debt.
    var details: [String] = []
    /// The morning's feeling and what it changes in the measured score, apart from the formula; `nil` without a feeling.
    var feeling: String?
    var rule: String
    var primaryAction: Action?
    var restoreTitle: String?

    /// `checkIn`: the day's check-in, used to read an estimated score. `loadAdjustments`: the day's load increases, empty
    /// if no set reached the top of its range, `nil` when they are not calculated (see `LoadPreview`).
    /// `progress`: the done session has no start button or day's loads anymore; the one in progress is resumed.
    /// `sleepGoalMinutes`: the profile's sleep goal, which decides whether the reading says the night was short. `insight`: what
    /// the calculation says about itself (`TodayInsight`). `runPace`: the target pace of the day's run, said with its origin while
    /// the run is still to do (`calendar` dates the effort it comes from). `adaptationEnabled`: the profile setting; off, the
    /// check-in pain does not close the increase and the screen does not say so.
    static func make(recovery: DailyRecovery, session: TodaySession, checkIn: CheckIn?, directory: ExerciseDirectory,
                     loadAdjustments: [SessionAdjustment]?, progress: Progress = .toStart,
                     sleepGoalMinutes: Int = SleepGoal.defaultMinutes, insight: RecoveryInsight? = nil,
                     runPace: RunPaceTarget? = nil, adaptationEnabled: Bool = true, calendar: Calendar = .current) -> WhyContent {
        let signals = WhySignals.make(recovery: recovery, checkIn: checkIn)
        let pace = progress == .toStart ? runPace.map { WhyRunPace.change($0, calendar: calendar) } : nil
        return WhyContent(
            reading: WhyReading.make(recovery: recovery, session: session, sleepGoalMinutes: sleepGoalMinutes),
            spokenReading: WhyReading.spokenText(recovery: recovery, session: session, sleepGoalMinutes: sleepGoalMinutes),
            changes: WhyChanges.make(recovery: recovery, session: session, directory: directory,
                                     loadAdjustments: progress == .done ? nil : loadAdjustments, listsLoads: progress != .done,
                                     painHold: adaptationEnabled ? WhyChanges.painHold(checkIn: checkIn, recovery: recovery) : nil)
                + (pace.map { [$0] } ?? []),
            signals: signals.signals,
            formula: signals.formula,
            details: WhyDetails.lines(recovery: recovery, insight: insight),
            feeling: WhyDetails.feeling(recovery: recovery, checkIn: checkIn),
            rule: rule(for: recovery.category),
            primaryAction: primaryAction(for: session, progress: progress),
            restoreTitle: restoreTitle(for: session))
    }

    // MARK: - Rule

    static func rule(for category: RecoveryCategory) -> String {
        switch category {
        case .optimal:
            String(localized: "À 90 et plus, la séance prévue reste telle quelle.", bundle: .module)
        case .normal:
            String(localized: "Entre 65 et 89, la séance reste la même, avec 15 secondes de repos en plus entre les séries.",
                   bundle: .module)
        case .moderateFatigue:
            String(localized: """
                Entre 40 et 64, la séance perd 20 % de son volume, l'effort est plafonné à RPE 7,5 et les repos \
                s'allongent de 45 secondes.
                """, bundle: .module)
        case .overreached:
            String(localized: "Sous 40, la séance laisse place à 20 minutes de mobilité ou à du repos, au choix.", bundle: .module)
        }
    }

    // MARK: - Buttons

    /// Mobility when overreaching replaced the session, « Valider et démarrer » for any other strength session;
    /// nothing on a rest day, a run day or without a program. A session in progress is resumed; a done session has no button.
    private static func primaryAction(for session: TodaySession, progress: Progress) -> Action? {
        guard case .strength = session.plannedDay else { return nil }
        switch progress {
        case .inProgress: return .resumeSession
        case .done: return nil
        case .toStart: break
        }
        if session.status == .adjusted, session.adjusted?.isReplacedByMobility == true {
            return .startMobility
        }
        return .startSession
    }

    private static func restoreTitle(for session: TodaySession) -> String? {
        switch session.status {
        case .planned: nil
        case .adjusted: String(localized: "Rétablir la séance d'origine", bundle: .module)
        case .restored: String(localized: "Revenir à l'ajustée", bundle: .module)
        }
    }

    // MARK: - Shared helpers

    /// « A », « A et B », « A, B et C ».
    static func list(_ items: [String]) -> String {
        items.formatted(.list(type: .and).locale(PulseLocale.current))
    }

    /// The nearest integer, as the gauge displays it; 0 for a non-finite value.
    static func rounded(_ value: Double) -> Int {
        Int(exactly: value.rounded()) ?? 0
    }
}
