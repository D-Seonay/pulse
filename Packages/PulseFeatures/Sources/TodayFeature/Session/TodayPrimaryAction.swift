import Foundation
import PulseDomain
import PulseServices

/// L'action principale de la séance du jour, ancrée en bas de l'accueil (`pulseDockedAction`) : une seule à la fois, sous le
/// pouce, quelle que soit la position du défilement. La carte « Séance du jour » ne garde que les choix secondaires.
enum TodayPrimaryAction: Equatable {
    /// « Démarrer la séance », « Démarrer quand même » : la musculation de la carte.
    case startSession(title: String)
    /// « 20 min de mobilité » : le surmenage remplace la musculation du jour.
    case startMobility
    /// « Démarrer la course » : la course telle que la carte la montre.
    case startRun(RunLaunch)
    /// « Reprendre la séance » : une séance est en cours.
    case resumeSession

    /// Rien tant que le check-in attend : le formulaire a son propre bouton, et la carte garde l'action de la séance en bouton
    /// secondaire (« Démarrer sans check-in », « Démarrer la course », « Reprendre la séance »). Rien non plus un jour de repos,
    /// une fois la séance ou la course faite, ou sans programme : la carte n'y a qu'un choix secondaire, ou aucun.
    static func make(card: SessionCardState, score: TodayScore?) -> TodayPrimaryAction? {
        if case .needsCheckIn = score { return nil }
        switch card {
        case .strength(let strength): return .startSession(title: strength.startButton)
        case .mobilityOrRest: return .startMobility
        case .run(let run): return run.isDone ? nil : .startRun(run.launch)
        case .inProgress: return .resumeSession
        case .loading, .rest, .noProgram, .done: return nil
        }
    }

    var title: String {
        switch self {
        case .startSession(let title): title
        case .startMobility: String(localized: "20 min de mobilité", bundle: .module)
        case .startRun: String(localized: "Démarrer la course", bundle: .module)
        case .resumeSession: String(localized: "Reprendre la séance", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .startSession, .resumeSession: "play.fill"
        case .startMobility: "figure.flexibility"
        case .startRun: "figure.run"
        }
    }

    /// L'identifiant que les tests d'interface cherchent : celui que le bouton portait dans la carte.
    var identifier: String {
        switch self {
        case .startSession, .startMobility: TodayIdentifiers.sessionStart
        case .startRun: TodayIdentifiers.runStart
        case .resumeSession: TodayIdentifiers.sessionResume
        }
    }
}
