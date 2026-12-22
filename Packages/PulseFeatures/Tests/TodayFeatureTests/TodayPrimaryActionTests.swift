import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// L'action ancrée en bas de l'accueil (#334) : une seule à la fois, la même que la carte proposait, et rien tant que le
/// check-in attend.
struct TodayPrimaryActionTests {
    private static var scored: TodayScore {
        let now = TodayClock.date("2026-11-02T08:00")
        return .scored(DailyRecovery(day: TodayClock.date("2026-11-02T00:00"), score: 72, category: RecoveryCategory(score: 72),
                                     isEstimated: false, calibration: .ready, originalSessionChosen: nil,
                                     createdAt: now, updatedAt: now))
    }

    private static var strength: SessionCardState {
        .strength(StrengthCard(
            title: "Push", badge: .planned,
            summary: SessionSummary(setCount: 19, estimatedMinutes: 55, maxRPE: 7.5, topMuscles: [], muscleWeights: [:]),
            showsWhy: false, originButton: nil, startButton: "Démarrer la séance"))
    }

    private static func run(isDone: Bool = false) -> SessionCardState {
        .run(RunCard(title: "Fractionné", launch: RunLaunch(title: "Fractionné"), isDone: isDone))
    }

    @Test func eachCardDocksTheActionItOffered() {
        #expect(TodayPrimaryAction.make(card: Self.strength, score: Self.scored) == .startSession(title: "Démarrer la séance"))
        #expect(TodayPrimaryAction.make(card: .mobilityOrRest(dayName: "Push"), score: Self.scored) == .startMobility)
        #expect(TodayPrimaryAction.make(card: Self.run(), score: Self.scored) == .startRun(RunLaunch(title: "Fractionné")))
        #expect(TodayPrimaryAction.make(card: .inProgress(title: "Push"), score: Self.scored) == .resumeSession)
    }

    /// Un repos (même avec la mobilité suggérée, un choix secondaire), une course faite, sans programme ou avant la lecture :
    /// rien n'est ancré.
    @Test func cardsWithoutAMainActionDockNothing() {
        #expect(TodayPrimaryAction.make(card: .rest(next: nil, suggestsMobility: true), score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: Self.run(isDone: true), score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: .noProgram, score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: .loading, score: nil) == nil)
    }

    /// Le check-in garde son bouton principal : la carte offre alors la séance, la course ou la reprise en secondaire.
    @Test func nothingIsDockedWhileTheCheckInWaits() {
        let waiting = TodayScore.needsCheckIn(missing: Factor.allCases)
        #expect(TodayPrimaryAction.make(card: Self.strength, score: waiting) == nil)
        #expect(TodayPrimaryAction.make(card: Self.run(), score: waiting) == nil)
        #expect(TodayPrimaryAction.make(card: .inProgress(title: "Push"), score: waiting) == nil)
    }

    /// Le bouton ancré garde l'identifiant que les tests d'interface cherchaient dans la carte.
    @Test func theDockedButtonKeepsItsIdentifier() {
        #expect(TodayPrimaryAction.startSession(title: "Démarrer").identifier == TodayIdentifiers.sessionStart)
        #expect(TodayPrimaryAction.startMobility.identifier == TodayIdentifiers.sessionStart)
        #expect(TodayPrimaryAction.startRun(RunLaunch(title: "Course")).identifier == TodayIdentifiers.runStart)
        #expect(TodayPrimaryAction.resumeSession.identifier == TodayIdentifiers.sessionResume)
    }
}
