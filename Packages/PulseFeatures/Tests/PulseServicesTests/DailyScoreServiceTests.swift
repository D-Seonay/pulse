import Foundation
import PulseDomain
import PulseServices
import Testing

struct DailyScoreServiceTests: DailyScoreTesting {
    private func yesterday() -> DailyRecovery {
        DailyRecovery(day: TestClock.date("2026-11-01T00:00"), score: 70, category: .normal, isEstimated: false,
                      calibration: .ready, frozenAt: TestClock.date("2026-11-01T12:00"),
                      createdAt: TestClock.date("2026-11-01T08:00"), updatedAt: TestClock.date("2026-11-01T12:00"))
    }

    @Test func before4amReturnsYesterday() async throws {
        let fixture = fixture()
        let previous = yesterday()
        try await fixture.repository.save(previous)
        let now = TestClock.date("2026-11-02T03:59")
        let result = try await fixture.service.update(nights: await nights(.goodNight, at: now), now: now)
        #expect(result == .beforeDayStart(yesterday: previous))
        #expect(try await records(fixture, on: "2026-11-02T00:00").isEmpty)
    }

    @Test func before4amWithoutYesterdayReturnsNil() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T01:00")
        let result = try await fixture.service.update(nights: await nights(.goodNight, at: now), now: now)
        #expect(result == .beforeDayStart(yesterday: nil))
    }

    @Test func morningMeasuredScoreIsSaved() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T08:00")
        let recovery = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: now), now: now))
        #expect(recovery.category == .optimal)
        #expect(recovery.isEstimated == false)
        #expect(recovery.frozenAt == nil)
        #expect(recovery.day == TestClock.date("2026-11-02T00:00"))
        #expect(try await records(fixture, on: "2026-11-02T00:00").count == 1)
    }

    @Test func newDataBeforeNoonRecomputes() async throws {
        let fixture = fixture()
        let early = TestClock.date("2026-11-02T07:00")
        let first = try scored(try await fixture.service.update(nights: await nights(.badNight, at: early), now: early))
        #expect(first.category == .moderateFatigue)
        let later = TestClock.date("2026-11-02T09:00")
        let second = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: later), now: later))
        #expect(second.category == .optimal)
        let stored = try await records(fixture, on: "2026-11-02T00:00")
        #expect(stored.count == 1 && stored.first?.category == .optimal)
    }

    @Test func measuredReplacesCheckInBeforeNoon() async throws {
        let fixture = fixture()
        let early = TestClock.date("2026-11-02T07:00")
        let estimated = try await fixture.service.saveCheckIn(CheckInAnswers(sleep: 3, pain: 3, motivation: 3), now: early)
        #expect(estimated.isEstimated)
        let later = TestClock.date("2026-11-02T08:00")
        let measured = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: later), now: later))
        #expect(measured.isEstimated == false)
        #expect(try await records(fixture, on: "2026-11-02T00:00").first?.isEstimated == false)
    }

    /// Un score écrit à 8 h sur une nuit partielle : la passe de midi applique d'abord la mesure fraîche, puis fige. Les
    /// passes suivantes ne changent plus rien.
    @Test func noonFreezesTheUpToDateScore() async throws {
        let fixture = fixture()
        let morning = TestClock.date("2026-11-02T08:00")
        let first = try scored(try await fixture.service.update(nights: await nights(.badNight, at: morning), now: morning))
        #expect(first.category == .moderateFatigue)
        let noon = TestClock.date("2026-11-02T12:00")
        let frozen = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: noon), now: noon))
        #expect(frozen.category == .optimal && frozen.sdnnMs == 56)
        #expect(frozen.frozenAt == noon)
        #expect(frozen.id == first.id && frozen.createdAt == morning)
        #expect(try await records(fixture, on: "2026-11-02T00:00") == [frozen])
        let again = TestClock.date("2026-11-02T15:00")
        let unchanged = try scored(try await fixture.service.update(nights: await nights(.badNight, at: again), now: again))
        #expect(unchanged == frozen)
    }

    /// À la passe qui fige, des données qui ne suffisent plus (lecture vide) gardent le score enregistré, et le figent.
    @Test func noonFreezesTheStoredScoreWhenTheFreshDataFallShort() async throws {
        let fixture = fixture()
        let morning = TestClock.date("2026-11-02T08:00")
        let first = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: morning), now: morning))
        let noon = TestClock.date("2026-11-02T12:10")
        let frozen = try scored(try await fixture.service.update(nights: await nights(.noData, at: noon), now: noon))
        #expect(frozen.score == first.score && frozen.category == first.category && frozen.frozenAt == noon)
        #expect(try await records(fixture, on: "2026-11-02T00:00") == [frozen])
    }

    /// A held freeze (cycle setting on but unreadable) saves the measure after noon without freezing it (#291).
    @Test func aHeldFreezeLeavesTheAfternoonScoreOpen() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T14:00")
        let held = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: now), plannedDay: .noProgram,
                                                               sleepGoalMinutes: SleepGoal.defaultMinutes, holdsFreeze: true,
                                                               now: now))
        #expect(held.frozenAt == nil)
        let later = TestClock.date("2026-11-02T15:00")
        let frozen = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: later), now: later))
        #expect(frozen.frozenAt == later && frozen.id == held.id)
    }

    @Test func afterNoonWithoutScoreSavesAFrozenMeasure() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T14:00")
        let recovery = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: now), now: now))
        #expect(recovery.frozenAt == now)
        #expect(recovery.category == .optimal)
    }

    @Test func afterNoonCheckInStaysOpenThenFreezes() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T14:00")
        let result = try await fixture.service.update(nights: await nights(.threeNights, at: now), now: now)
        #expect(result == .needsCheckIn(missing: [.hrv, .restingHeartRate, .sleep]))
        let estimated = try await fixture.service.saveCheckIn(CheckInAnswers(sleep: 2, pain: 2, motivation: 2), now: now)
        #expect(estimated.frozenAt == now)
        #expect(estimated.isEstimated)
    }

    @Test func checkInSavesAnEstimatedRecoveryAndTheCheckIn() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T08:00")
        let answers = CheckInAnswers(sleep: 4, pain: 2, motivation: 0)
        let recovery = try await fixture.service.saveCheckIn(answers, now: now)
        // 100 × 0,40 + 50 × 0,35 = 57,5 : le score estimé est entier, comme le score mesuré (#202).
        #expect(recovery.score == 58)
        #expect(recovery.isEstimated && recovery.frozenAt == nil)
        #expect(recovery.missingFactors == Factor.allCases)
        #expect(recovery.calibration == .calibrating(nights: 0))
        let day = TestClock.date("2026-11-02T00:00")
        let checkIns = try await fixture.repository.checkIns(from: day, to: TestClock.date("2026-11-03T00:00"))
        #expect(checkIns.count == 1 && checkIns.first?.answers == answers && checkIns.first?.score == recovery.score)
    }

    @Test func frozenDayRejectsCheckIn() async throws {
        let fixture = fixture()
        let noon = TestClock.date("2026-11-02T12:00")
        _ = try await fixture.service.update(nights: await nights(.goodNight, at: noon), now: noon)
        await #expect(throws: DailyScoreError.frozen) {
            try await fixture.service.saveCheckIn(CheckInAnswers(sleep: 1, pain: 1, motivation: 1), now: noon)
        }
    }

    @Test func insufficientDataNeedsCheckIn() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T08:00")
        let result = try await fixture.service.update(nights: await nights(.noData, at: now), now: now)
        #expect(result == .needsCheckIn(missing: [.hrv, .restingHeartRate, .sleep]))
        #expect(try await records(fixture, on: "2026-11-02T00:00").isEmpty)
    }

    @Test func existingCheckInIsKeptWhileDataStaysInsufficient() async throws {
        let fixture = fixture()
        let early = TestClock.date("2026-11-02T07:00")
        let estimated = try await fixture.service.saveCheckIn(CheckInAnswers(sleep: 3, pain: 3, motivation: 3), now: early)
        let later = TestClock.date("2026-11-02T09:00")
        let result = try await fixture.service.update(nights: await nights(.noData, at: later), now: later)
        #expect(result == .scored(estimated))
    }

    @Test func measuredRecoveryCarriesRawValues() async throws {
        let fixture = fixture()
        let now = TestClock.date("2026-11-02T08:00")
        let recovery = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: now), now: now))
        #expect(recovery.sdnnMs == 56)
        #expect(recovery.restingHeartRate == 48)
        #expect(recovery.asleepMinutes == 480)
        #expect(recovery.deepMinutes == 96)
        #expect(recovery.sdnnBaselineMs != nil)
        #expect(recovery.restingHeartRateBaseline != nil)
        #expect(recovery.hrvScore != nil && recovery.restingHeartRateScore != nil && recovery.sleepScore != nil)
        #expect(recovery.calibration == .ready)
        #expect(recovery.missingFactors.isEmpty && recovery.adjustments.isEmpty)
    }

    @Test func dayStartAndFreezeFollowTheCalendarOnDSTDay() async throws {
        let fixture = fixture()
        let dayStart = TestClock.date("2026-10-25T00:00")
        let early = TestClock.date("2026-10-25T03:59")
        let before = try await fixture.service.update(nights: await nights(.goodNight, at: early), now: early)
        #expect(before == .beforeDayStart(yesterday: nil))
        let start = TestClock.date("2026-10-25T04:00")
        let measured = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: start), now: start))
        #expect(measured.day == dayStart && measured.frozenAt == nil)
        let noon = TestClock.date("2026-10-25T12:00")
        let frozen = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: noon), now: noon))
        #expect(frozen.day == dayStart && frozen.frozenAt == noon)
    }

    @Test(arguments: ["2026-11-02", "2026-10-25"])
    func freezeHappensAtNoonSharpNotBefore(day: String) async throws {
        let fixture = fixture()
        let beforeNoon = TestClock.date("\(day)T11:59")
        let open = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: beforeNoon), now: beforeNoon))
        #expect(open.frozenAt == nil)
        #expect(try await records(fixture, on: "\(day)T00:00").first?.frozenAt == nil)
        let noon = TestClock.date("\(day)T12:00")
        let frozen = try scored(try await fixture.service.update(nights: await nights(.goodNight, at: noon), now: noon))
        #expect(frozen.frozenAt == noon)
        #expect(try await records(fixture, on: "\(day)T00:00").first?.frozenAt == noon)
    }

    @Test func unchangedNightsDoNotSaveAgainBeforeNoon() async throws {
        let repository = CountingRecoveryRepository(calendar: calendar)
        let service = DailyScoreService(recovery: repository, calendar: calendar)
        let early = TestClock.date("2026-11-02T07:00")
        let first = try scored(try await service.update(nights: await nights(.goodNight, at: early), now: early))
        let later = TestClock.date("2026-11-02T09:00")
        let second = try scored(try await service.update(nights: await nights(.goodNight, at: later), now: later))
        #expect(await repository.recoverySaves == 1)
        #expect(second == first)
    }

    @Test func changedNightsStillSaveBeforeNoon() async throws {
        let repository = CountingRecoveryRepository(calendar: calendar)
        let service = DailyScoreService(recovery: repository, calendar: calendar)
        let early = TestClock.date("2026-11-02T07:00")
        _ = try await service.update(nights: await nights(.badNight, at: early), now: early)
        let later = TestClock.date("2026-11-02T09:00")
        let second = try scored(try await service.update(nights: await nights(.goodNight, at: later), now: later))
        #expect(await repository.recoverySaves == 2)
        #expect(second.updatedAt == later)
    }

    @Test func anEmptySuccessfulReadKeepsTodaysStoredScore() async throws {
        let fixture = fixture()
        let cache = InMemoryHealthSampleCache()
        let morning = TestClock.date("2026-11-02T08:00")
        let measuredSource = ScenarioHealthSource(scenario: .goodNight, now: morning, calendar: calendar)
        let first = await NightHistory(source: measuredSource, cache: cache, calendar: calendar).refresh(now: morning)
        let stored = try scored(try await fixture.service.update(nights: first.nights, now: morning))

        // Lecture complète sans erreur et sans échantillon : Santé a perdu l'ancre et ne montre plus rien.
        let later = TestClock.date("2026-11-02T10:00")
        let emptySource = ScriptedHealthSource()
        for signal in NightSignal.allCases {
            let nothing = HealthSampleChanges(kind: signal.kind, added: [], deletedHealthKitUUIDs: [], anchor: Data([2]), isFullRead: true)
            await emptySource.enqueue(.success(nothing), for: signal)
        }
        let empty = await NightHistory(source: emptySource, cache: cache, calendar: calendar).refresh(now: later)
        #expect(empty.readAt == later)
        #expect(empty.nights.allSatisfy { $0.sdnnMs == nil && $0.restingHeartRate == nil && $0.sleep == nil })
        let result = try await fixture.service.update(nights: empty.nights, now: later)
        #expect(result == .scored(stored))
    }
}

/// L'objectif de sommeil du profil : il entre dans le score du jour tant que celui-ci n'est pas figé.
extension DailyScoreServiceTests {
    /// Sept nuits de fréquence au repos à 50, puis la nuit du jour : 50 bpm et 420 min sans phases.
    /// Le facteur sommeil vaut 87,5 contre l'objectif par défaut, 100 contre un objectif de 7 h.
    private func plainNights() -> [NightSample] {
        let today = TestClock.date("2026-11-02T00:00")
        let history = (1...7).map { offset in
            NightSample(day: calendar.date(byAdding: .day, value: -offset, to: today) ?? today, sdnnMs: nil, restingHeartRate: 50,
                        sleep: nil)
        }
        return history + [NightSample(day: today, sdnnMs: nil, restingHeartRate: 50,
                                      sleep: SleepSummary(asleepMinutes: 420, deepMinutes: nil))]
    }

    @Test func goalChangeRecomputesBeforeNoon() async throws {
        let repository = CountingRecoveryRepository(calendar: calendar)
        let service = DailyScoreService(recovery: repository, calendar: calendar)
        let first = try scored(try await service.update(nights: plainNights(), sleepGoalMinutes: 480,
                                                        now: TestClock.date("2026-11-02T09:00")))
        #expect(first.sleepScore == 87.5)
        let second = try scored(try await service.update(nights: plainNights(), sleepGoalMinutes: 420,
                                                         now: TestClock.date("2026-11-02T09:30")))
        #expect(second.sleepScore == 100)
        #expect(second.id == first.id)
        #expect(await repository.recoverySaves == 2)
    }

    @Test func sameGoalDoesNotRewriteTheScore() async throws {
        let repository = CountingRecoveryRepository(calendar: calendar)
        let service = DailyScoreService(recovery: repository, calendar: calendar)
        let first = try scored(try await service.update(nights: plainNights(), sleepGoalMinutes: 420,
                                                        now: TestClock.date("2026-11-02T09:00")))
        let second = try scored(try await service.update(nights: plainNights(), sleepGoalMinutes: 420,
                                                         now: TestClock.date("2026-11-02T09:30")))
        #expect(second == first)
        #expect(await repository.recoverySaves == 1)
    }

    /// La passe qui fige compte encore l'objectif du moment ; une fois le score figé, un nouvel objectif n'y change rien.
    @Test func goalChangeIsAppliedByTheFreezingPassThenIgnored() async throws {
        let fixture = fixture()
        let first = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: 480,
                                                                now: TestClock.date("2026-11-02T09:00")))
        #expect(first.sleepScore == 87.5)
        let afterNoon = TestClock.date("2026-11-02T13:00")
        let frozen = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: 420, now: afterNoon))
        #expect(frozen.sleepScore == 100 && frozen.score > first.score)
        #expect(frozen.frozenAt == afterNoon)
        let later = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: 480,
                                                                now: TestClock.date("2026-11-02T14:00")))
        #expect(later == frozen)
        #expect(try await records(fixture, on: "2026-11-02T00:00").first?.sleepScore == 100)
    }

    /// Un profil illisible à la passe qui fige : le score enregistré est figé tel quel, sans retomber sur l'objectif par défaut.
    @Test func unreadableProfileFreezesTheStoredScoreAsIs() async throws {
        let fixture = fixture()
        let stored = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: 420,
                                                                 now: TestClock.date("2026-11-02T09:00")))
        let afterNoon = TestClock.date("2026-11-02T13:00")
        let frozen = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: nil, now: afterNoon))
        #expect(frozen.sleepScore == 100 && frozen.score == stored.score && frozen.frozenAt == afterNoon)
    }

    @Test func unreadableProfileKeepsTheStoredScore() async throws {
        let repository = CountingRecoveryRepository(calendar: calendar)
        let service = DailyScoreService(recovery: repository, calendar: calendar)
        let stored = try scored(try await service.update(nights: plainNights(), sleepGoalMinutes: 420,
                                                         now: TestClock.date("2026-11-02T09:00")))
        let result = try await service.update(nights: plainNights(), sleepGoalMinutes: nil, now: TestClock.date("2026-11-02T10:00"))
        #expect(result == .scored(stored))
        #expect(await repository.recoverySaves == 1)
    }

    @Test func unreadableProfileWithoutScoreUsesTheDefault() async throws {
        let fixture = fixture()
        let recovery = try scored(try await fixture.service.update(nights: plainNights(), sleepGoalMinutes: nil,
                                                                   now: TestClock.date("2026-11-02T09:00")))
        #expect(recovery.sleepScore == 87.5)
    }
}
