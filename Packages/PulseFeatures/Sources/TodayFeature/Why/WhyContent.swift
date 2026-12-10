import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Tout ce que dit l'écran « Pourquoi » : la lecture de la nuit en français, une ligne par ajustement, les signaux du score avec
/// la formule aux poids appliqués, la règle de la catégorie et les boutons. Une fonction pure, sans vue ni horloge.
struct WhyContent: Equatable, Sendable {
    /// Un ajustement : la pastille (« −4 », « 7,5 »), son titre et, s'il y a lieu, ce qu'il change en pratique.
    struct Change: Equatable, Sendable {
        var pill: String
        var title: String
        var detail: String?
        /// Le détail tel que VoiceOver le dit quand il diffère de l'affiché (« 2 minutes 45 au lieu de 2 minutes … »).
        var spokenDetail: String?
        /// Le titre tel que VoiceOver le dit quand il diffère de l'affiché (une fourchette d'allure en toutes lettres).
        var spokenTitle: String?

        /// « Titre, détail » : la rangée lue d'un tenant, la pastille tue.
        var accessibilityLabel: String {
            let title = spokenTitle ?? title
            guard let detail = spokenDetail ?? detail else { return title }
            return String(localized: "\(title), \(detail)", bundle: .module)
        }
    }

    /// Un signal du score et sa valeur de 0 à 100 : une mesure de la nuit, ou une réponse du check-in.
    struct Signal: Equatable, Sendable {
        var title: String
        var score: Int
        /// Le titre tel que VoiceOver le dit quand il diffère de l'affiché (« Fréquence cardiaque au repos » pour « FC au repos »).
        var spokenTitle: String?

        /// « Sommeil, 56 sur 100 ».
        var accessibilityLabel: String {
            String(localized: "\(spokenTitle ?? title), \(PulseSpoken.outOf(score, 100))", bundle: .module)
        }
    }

    /// Où en est la séance de la carte : à démarrer, en cours (le bouton la reprend) ou faite (plus de bouton ni de charges du jour).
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
    /// La lecture avec les unités dites en toutes lettres, pour VoiceOver.
    var spokenReading: String
    var changes: [Change]
    var signals: [Signal]
    var formula: String
    /// Ce que le calcul a pris en compte : nuits de la ligne de base VFC, origine de la FC au repos, dette de sommeil.
    var details: [String] = []
    /// Le ressenti du matin et ce qu'il change au score mesuré, à part de la formule ; `nil` sans ressenti.
    var feeling: String?
    var rule: String
    var primaryAction: Action?
    var restoreTitle: String?

    /// `checkIn` : le check-in du jour, qui sert à lire un score estimé. `loadAdjustments` : les hausses de charge du jour, vides
    /// si aucune série n'a atteint le haut de sa fourchette, `nil` quand elles ne se calculent pas (voir `LoadPreview`).
    /// `progress` : la séance faite n'a plus de bouton de départ ni de charges du jour ; celle en cours se reprend.
    /// `sleepGoalMinutes` : l'objectif de sommeil du profil, qui décide si la lecture dit la nuit courte. `insight` : ce que le
    /// calcul dit de lui-même (`TodayInsight`). `runPace` : l'allure cible de la course du jour, dite avec son origine tant que
    /// la course reste à faire (`calendar` date l'effort d'où elle vient). `adaptationEnabled` : le réglage du profil ; coupé, la
    /// douleur du check-in ne ferme pas la hausse et l'écran ne le dit pas.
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

    // MARK: - Règle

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

    // MARK: - Boutons

    /// La mobilité quand le surmenage a remplacé la séance, « Valider et démarrer » pour toute autre séance de musculation ;
    /// rien un jour de repos, de course ou sans programme. Une séance en cours se reprend ; une séance faite n'a plus de bouton.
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

    // MARK: - Aides communes

    /// « A », « A et B », « A, B et C ».
    static func list(_ items: [String]) -> String {
        items.formatted(.list(type: .and).locale(PulseLocale.current))
    }

    /// L'entier le plus proche, comme l'affiche la jauge ; 0 pour une valeur non finie.
    static func rounded(_ value: Double) -> Int {
        Int(exactly: value.rounded()) ?? 0
    }
}
