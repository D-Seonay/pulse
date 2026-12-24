import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// The action docked at the bottom of Today (#334): only one at a time, the same one the card offered, and nothing while the
/// check-in waits.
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

    /// A rest (even with mobility suggested, a secondary choice), a finished run, no program or before the read:
    /// nothing is docked.
    @Test func cardsWithoutAMainActionDockNothing() {
        #expect(TodayPrimaryAction.make(card: .rest(next: nil, suggestsMobility: true), score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: Self.run(isDone: true), score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: .noProgram, score: Self.scored) == nil)
        #expect(TodayPrimaryAction.make(card: .loading, score: nil) == nil)
    }

    /// The check-in keeps its main button: the card then offers the session, the run or the resume as secondary.
    @Test func nothingIsDockedWhileTheCheckInWaits() {
        let waiting = TodayScore.needsCheckIn(missing: Factor.allCases)
        #expect(TodayPrimaryAction.make(card: Self.strength, score: waiting) == nil)
        #expect(TodayPrimaryAction.make(card: Self.run(), score: waiting) == nil)
        #expect(TodayPrimaryAction.make(card: .inProgress(title: "Push"), score: waiting) == nil)
    }

    /// The docked button keeps the identifier that the UI tests looked for in the card.
    @Test func theDockedButtonKeepsItsIdentifier() {
        #expect(TodayPrimaryAction.startSession(title: "Démarrer").identifier == TodayIdentifiers.sessionStart)
        #expect(TodayPrimaryAction.startMobility.identifier == TodayIdentifiers.sessionStart)
        #expect(TodayPrimaryAction.startRun(RunLaunch(title: "Course")).identifier == TodayIdentifiers.runStart)
        #expect(TodayPrimaryAction.resumeSession.identifier == TodayIdentifiers.sessionResume)
    }
}
