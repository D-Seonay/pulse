import Foundation
import PulseDomain
import PulseServices

/// The main action of today's session, docked at the bottom of Today (`pulseDockedAction`): only one at a time, under the
/// thumb, whatever the scroll position. The « Séance du jour » card keeps only the secondary choices.
enum TodayPrimaryAction: Equatable {
    /// « Démarrer la séance », « Démarrer quand même »: the strength session of the card.
    case startSession(title: String)
    /// « 20 min de mobilité »: overreaching replaces today's strength session.
    case startMobility
    /// « Démarrer la course »: the run as the card shows it.
    case startRun(RunLaunch)
    /// « Reprendre la séance »: a session is in progress.
    case resumeSession

    /// Nothing while the check-in is waiting: the form has its own button, and the card keeps the session action as a secondary
    /// button (« Démarrer sans check-in », « Démarrer la course », « Reprendre la séance »). Nothing either on a rest day,
    /// once the session or run is done, or without a program: the card has only a secondary choice there, or none.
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

    /// The identifier the UI tests look for: the one the button carried in the card.
    var identifier: String {
        switch self {
        case .startSession, .startMobility: TodayIdentifiers.sessionStart
        case .startRun: TodayIdentifiers.runStart
        case .resumeSession: TodayIdentifiers.sessionResume
        }
    }
}
