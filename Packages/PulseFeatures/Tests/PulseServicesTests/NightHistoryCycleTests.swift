import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Synchronization
import Testing

/// Une lecture d'un signal demandée à la source : d'où, et depuis une ancre ou non.
private struct NightSignalRead: Equatable {
    var signal: NightSignal
    var start: Date
    var anchored: Bool
}

/// Les nuits de la ligne de base lutéale (#278) : quand les phases lutéales des deux derniers cycles sortent des 60 jours, la
/// VFC, la FC au repos et le sommeil sont lus plus loin, et les nuits de ces phases sont rendues à part pour le seul score.
struct NightHistoryCycleTests {
    private let now = TestClock.date("2026-12-08T08:00")
    private var calendar: Calendar { TestClock.calendar }
    private var today: Date { calendar.startOfDay(for: now) }

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: today) ?? today
    }

    /// Quatre règles de 5 jours tous les 28 jours, les dernières commencées au jour 1 d'un cycle dont aujourd'hui est le jour
    /// `cycleDay`.
    private func flowDays(cycleDay: Int) -> [Date] {
        (0..<4).flatMap { cycle in (0..<5).map { daysAgo(cycleDay - 1 + cycle * 28 - $0) } }
    }

    private func cycle(day cycleDay: Int) throws -> CycleContext {
        let estimate = try #require(CycleEstimator.estimate(flowDays: flowDays(cycleDay: cycleDay), on: now, calendar: calendar))
        return try #require(estimate.context)
    }

    /// 130 nuits : sommeil 23 h → 7 h, une SDNN à 3 h (45 ms dans les phases lutéales `luteal`, 60 ailleurs), une FC au repos
    /// Apple à 7 h 30 (56 dans ces phases, 50 ailleurs). Une lecture ancrée ne rapporte rien de neuf.
    private final class LongSource: HealthSampleSource, Sendable {
        let samples: [HealthSampleKind: [CachedHealthSample]]
        let reads = Mutex<[NightSignalRead]>([])

        init(today: Date, calendar: Calendar, luteal: [ClosedRange<Date>]) {
            var samples: [HealthSampleKind: [CachedHealthSample]] = [:]
            for age in 0..<130 {
                let day = calendar.date(byAdding: .day, value: -age, to: today) ?? today
                let inLuteal = luteal.contains { $0.contains(day) }
                let at = { (minutes: Int) in day.addingTimeInterval(Double(minutes) * 60) }
                samples[.sleep, default: []].append(CachedHealthSample(kind: .sleep, start: at(-60), end: at(420),
                                                                       sleepStage: .core, fetchedAt: today))
                samples[.sdnn, default: []].append(CachedHealthSample(kind: .sdnn, start: at(180), end: at(180),
                                                                      value: inLuteal ? 45 : 60, fetchedAt: today))
                samples[.restingHeartRate, default: []].append(
                    CachedHealthSample(kind: .restingHeartRate, start: at(450), end: at(450), value: inLuteal ? 56 : 50,
                                       fetchedAt: today))
            }
            self.samples = samples
        }

        func requestAuthorization() async throws {}

        func profileHints() async throws -> HealthProfileHints {
            HealthProfileHints()
        }

        func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
            reads.withLock { $0.append(NightSignalRead(signal: signal, start: start, anchored: anchor != nil)) }
            let anchorData = Data("ancre".utf8)
            guard anchor == nil else {
                return HealthSampleChanges(kind: signal.kind, added: [], deletedHealthKitUUIDs: [], anchor: anchorData,
                                           isFullRead: false)
            }
            let added = (samples[signal.kind] ?? []).filter { $0.start >= start }
            return HealthSampleChanges(kind: signal.kind, added: added, deletedHealthKitUUIDs: [], anchor: anchorData,
                                       isFullRead: true)
        }

        func lastRead(of signal: NightSignal) -> NightSignalRead? {
            reads.withLock { $0.last { $0.signal == signal } }
        }

        func clearReads() {
            reads.withLock { $0 = [] }
        }
    }

    private func source(for cycle: CycleContext) -> LongSource {
        LongSource(today: today, calendar: calendar, luteal: cycle.previousLutealPhases)
    }

    /// Jour 34 d'un cycle de 28 jours : la phase lutéale de l'avant-dernier cycle (il y a 74 à 62 jours) est entièrement sortie
    /// des 60 jours. Elle est lue, rendue à part, et le score du jour se compare de nouveau aux deux derniers cycles.
    @Test func lateLutealDayReadsTheOlderLutealPhase() async throws {
        let cycle = try cycle(day: 34)
        let source = source(for: cycle)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: cycle)

        #expect(snapshot.nights.count == 60, "Les nuits de l'écran et des autres bases ne changent pas")
        #expect(snapshot.cycleNights.map(\.day) == (62...74).reversed().map(daysAgo))
        #expect(snapshot.cycleNights.allSatisfy { $0.sdnnMs == 45 && $0.appleRestingHeartRate == 56 && $0.sleep != nil })
        for signal in [NightSignal.sdnn, .restingHeartRate, .sleep] {
            #expect(source.lastRead(of: signal)?.start == daysAgo(110))
        }
        #expect(source.lastRead(of: .heartRate)?.start == daysAgo(11), "La fréquence cardiaque brute garde ses 10 jours")

        let nights = snapshot.cycleNights + snapshot.nights
        let tonight = try #require(nights.last)
        let insight = RecoveryCalculator(calendar: calendar)
            .insight(day: today, today: tonight, history: Array(nights.dropLast()), cycle: cycle)
        #expect(insight.cycle == CycleInsight(phase: .luteal, hrvComparedToCycles: true, restingHeartRateComparedToCycles: true))
        #expect(insight.hrvBaselineNights == 26)
    }

    /// Le pire cas des 110 jours : deux cycles de 45 jours, puis le jour 47 d'un cycle estimé à 40 (la moyenne ramenée à 40,
    /// dernier jour de la phase lutéale, retard compris). La phase lutéale de l'avant-dernier cycle commence 104 jours avant :
    /// toutes ses nuits sont là, la première comprise (sa soirée, 105 jours avant, est lue).
    @Test func theWorstCaseStillReadsEveryNightOfTheOlderPhase() async throws {
        let flow = [46, 91, 136].flatMap { start in (0..<5).map { daysAgo(start - $0) } }
        let estimate = try #require(CycleEstimator.estimate(flowDays: flow, on: now, calendar: calendar))
        try #require(estimate.cycleDay == 47 && estimate.averageLength == 40)
        let cycle = try #require(estimate.context)
        try #require(cycle.phase == .luteal)
        #expect(cycle.previousLutealPhases == [daysAgo(104)...daysAgo(92), daysAgo(59)...daysAgo(47)])

        let snapshot = await NightHistory(source: source(for: cycle), cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: cycle)

        #expect(snapshot.cycleNights.map(\.day) == (92...104).reversed().map(daysAgo))
        #expect(snapshot.cycleNights.allSatisfy { $0.sdnnMs == 45 && $0.appleRestingHeartRate == 56 && $0.sleep != nil })
        let nights = snapshot.cycleNights + snapshot.nights
        let tonight = try #require(nights.last)
        let insight = RecoveryCalculator(calendar: calendar)
            .insight(day: today, today: tonight, history: Array(nights.dropLast()), cycle: cycle)
        #expect(insight.hrvBaselineNights == 26)
        #expect(insight.cycle?.restingHeartRateComparedToCycles == true)
    }

    /// Des règles non notées il y a environ trois mois : la phase d'avant l'oubli n'entre pas dans la ligne de base, rien n'est
    /// lu au-delà des 60 jours et aucune nuit n'est ajoutée.
    @Test func aForgottenPeriodReadsNothingMore() async throws {
        let flow = [33, 61, 117, 145].flatMap { start in (0..<5).map { daysAgo(start - $0) } }
        let cycle = try #require(CycleEstimator.estimate(flowDays: flow, on: now, calendar: calendar)?.context)
        try #require(cycle.phase == .luteal && cycle.previousLutealPhases.count == 2)
        let source = source(for: cycle)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: cycle)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(60))
    }

    @Test func withoutCycleTheReadStaysAtSixtyDays() async throws {
        let source = source(for: try cycle(day: 34))
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar).refresh(now: now)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(60))
        #expect(source.lastRead(of: .sleep)?.start == daysAgo(60))
    }

    /// Jour 17 : les deux dernières phases lutéales tiennent dans les 60 jours, rien de plus n'est lu.
    @Test func lutealPhasesInsideSixtyDaysReadNothingMore() async throws {
        let cycle = try cycle(day: 17)
        let source = source(for: cycle)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: cycle)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(60))
    }

    /// Hors phase lutéale, le score n'a pas besoin de ces nuits : la lecture va assez loin pour garder le cache prêt, mais aucune
    /// nuit n'est construite en plus.
    @Test func otherPhasesBuildNoExtraNight() async throws {
        let luteal = try cycle(day: 34)
        let follicular = CycleContext(phase: .follicular, previousLutealPhases: luteal.previousLutealPhases)
        let source = source(for: luteal)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: follicular)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(110))
    }

    /// La lecture plus large n'est complète qu'une fois : l'ancre des 60 jours ne couvre pas les jours plus anciens. Ensuite,
    /// avec ou sans cycle, la lecture repart de l'ancre.
    @Test func theWiderWindowIsReadInFullOnceThenFromTheAnchor() async throws {
        let cycle = try cycle(day: 34)
        let source = source(for: cycle)
        let history = NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar,
                                   windows: InMemoryHealthReadWindowStore())
        _ = await history.refresh(now: now)
        #expect(source.lastRead(of: .sdnn)?.anchored == false)

        source.clearReads()
        let widened = await history.refresh(now: now, cycle: cycle)
        #expect(source.lastRead(of: .sdnn) == .init(signal: .sdnn, start: daysAgo(110), anchored: false))
        #expect(source.lastRead(of: .heartRate)?.anchored == true)
        #expect(widened.cycleNights.count == 13)

        source.clearReads()
        let again = await history.refresh(now: now, cycle: cycle)
        #expect(source.lastRead(of: .sdnn)?.anchored == true)
        #expect(source.lastRead(of: .sleep)?.anchored == true)
        #expect(again.cycleNights == widened.cycleNights, "Les nuits anciennes viennent du cache")

        source.clearReads()
        _ = await history.refresh(now: now)
        #expect(source.lastRead(of: .sdnn)?.anchored == true)
    }

    /// Le passage du jour, suivi du cycle allumé au jour 34 : le score se compare aux deux dernières phases lutéales (45 ms et
    /// 56 bpm), et le passage rend ces nuits pour l'écran « Pourquoi » ; les nuits de l'écran restent les 60 habituelles.
    @Test func theDayPassScoresAgainstBothLutealPhases() async throws {
        let cycle = try cycle(day: 34)
        let tracking = CycleTracking(store: InMemoryCyclePreferenceStore(considersCycle: true),
                                     source: FakeCycleSource(flowDays: flowDays(cycleDay: 34)), calendar: calendar)
        let fixture = RefresherFixture(scenario: .goodNight, at: "2026-12-08T08:00", nightSource: source(for: cycle),
                                       cycle: tracking)
        try await fixture.adopt()

        let refresh = await fixture.refresher.refresh(origin: .foreground)

        guard case .scored(let recovery)? = refresh.score else { throw RefreshTestFailure.notScored(refresh.score) }
        #expect(recovery.restingHeartRateBaseline == 56)
        #expect(recovery.sdnnBaselineMs.map { Int($0.rounded()) } == 45)
        #expect(refresh.nights.count == 60)
        #expect(refresh.cycleNights.count == 13)
        let insight = TodayInsight.make(nights: refresh.cycleNights + refresh.nights, now: now, sleepGoalMinutes: 480,
                                        cycle: refresh.cycle, calendar: calendar)
        #expect(insight.cycle?.hrvComparedToCycles == true)
        #expect(insight.cycle?.restingHeartRateComparedToCycles == true)
    }
}
