import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Synchronization
import Testing

/// A signal read requested from the source: from where, and from an anchor or not.
private struct NightSignalRead: Equatable {
    var signal: NightSignal
    var start: Date
    var anchored: Bool
}

/// The nights of the luteal baseline (#278): when the luteal phases of the last two cycles fall outside the 60 days, HRV,
/// resting heart rate and sleep are read further back, and the nights of those phases are returned apart for the score only.
struct NightHistoryCycleTests {
    private let now = TestClock.date("2026-12-08T08:00")
    private var calendar: Calendar { TestClock.calendar }
    private var today: Date { calendar.startOfDay(for: now) }

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: today) ?? today
    }

    /// Four periods of 5 days every 28 days, the last ones started on day 1 of a cycle of which today is day `cycleDay`.
    private func flowDays(cycleDay: Int) -> [Date] {
        (0..<4).flatMap { cycle in (0..<5).map { daysAgo(cycleDay - 1 + cycle * 28 - $0) } }
    }

    private func cycle(day cycleDay: Int) throws -> CycleContext {
        let estimate = try #require(CycleEstimator.estimate(flowDays: flowDays(cycleDay: cycleDay), on: now, calendar: calendar))
        return try #require(estimate.context)
    }

    /// 130 nights: sleep 23:00 to 07:00, an SDNN at 03:00 (45 ms in the `luteal` luteal phases, 60 elsewhere), an Apple resting
    /// heart rate at 07:30 (56 in those phases, 50 elsewhere). An anchored read brings back nothing new.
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

    /// Day 34 of a 28-day cycle: the luteal phase of the second-to-last cycle (74 to 62 days ago) is entirely outside the
    /// 60 days. It is read, returned apart, and today's score is compared again with the last two cycles.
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

    /// The worst case of the 110 days: two cycles of 45 days, then day 47 of a cycle estimated at 40 (the average brought down
    /// to 40, last day of the luteal phase, delay included). The luteal phase of the second-to-last cycle starts 104 days
    /// before: all its nights are there, the first one included (its evening, 105 days before, is read).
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

    /// A period not logged about three months ago: the phase before the gap does not enter the baseline, nothing is read
    /// beyond the 60 days and no night is added.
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

    /// Day 17: the last two luteal phases fit within the 60 days, nothing more is read.
    @Test func lutealPhasesInsideSixtyDaysReadNothingMore() async throws {
        let cycle = try cycle(day: 17)
        let source = source(for: cycle)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: cycle)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(60))
    }

    /// Outside the luteal phase, the score does not need these nights: the read goes far enough to keep the cache ready, but no
    /// night is built in addition.
    @Test func otherPhasesBuildNoExtraNight() async throws {
        let luteal = try cycle(day: 34)
        let follicular = CycleContext(phase: .follicular, previousLutealPhases: luteal.previousLutealPhases)
        let source = source(for: luteal)
        let snapshot = await NightHistory(source: source, cache: InMemoryHealthSampleCache(), calendar: calendar)
            .refresh(now: now, cycle: follicular)
        #expect(snapshot.cycleNights.isEmpty)
        #expect(source.lastRead(of: .sdnn)?.start == daysAgo(110))
    }

    /// The wider read is complete only once: the 60-day anchor does not cover the older days. After that, with or without a
    /// cycle, the read starts again from the anchor.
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

    /// The day pass, followed by the cycle turned on at day 34: the score is compared with the last two luteal phases (45 ms
    /// and 56 bpm), and the pass returns these nights for the « Pourquoi » screen; the screen's nights stay the usual 60.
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
        let insight = TodayInsight.make(nights: refresh.allNights, now: now, sleepGoalMinutes: 480,
                                        cycle: refresh.cycle, calendar: calendar)
        #expect(insight.cycle?.hrvComparedToCycles == true)
        #expect(insight.cycle?.restingHeartRateComparedToCycles == true)
    }
}
