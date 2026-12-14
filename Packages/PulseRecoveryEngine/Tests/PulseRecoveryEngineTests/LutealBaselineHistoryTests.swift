import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// L'historique que demande la ligne de base lutéale (#278) : les phases lutéales des deux derniers cycles. Avec 60 nuits, la
/// plus ancienne sort de l'historique en cours de phase (dès le jour 21 pour des cycles de 28 jours, entièrement au jour 33) et
/// la référence change sans raison physiologique ; il faut alors donner au calcul les nuits plus anciennes de ces deux phases.
@Suite struct LutealBaselineHistoryTests {
    let calculator = RecoveryCalculator(calendar: TestCalendar.paris)
    /// Le jour tardif de la phase ; le jour précoce est dans le même cycle, quelques jours avant.
    let lateDay = TestCalendar.day(2026, 12, 8)

    struct Unexpected: Error {}

    /// Quatre règles de 5 jours tous les `length` jours, les dernières commencées au jour 1 du cycle de `lateDay`, qui est au
    /// jour `lateCycleDay` : trois cycles complets avant le cycle en cours.
    func flowDays(length: Int, lateCycleDay: Int) -> [Date] {
        (0..<4).flatMap { cycle in
            (0..<5).map { TestCalendar.shift(lateDay, by: -(lateCycleDay - 1 + cycle * length) + $0) }
        }
    }

    func context(_ flow: [Date], on day: Date) throws -> CycleContext {
        let estimate = try #require(CycleEstimator.estimate(flowDays: flow, on: day, calendar: TestCalendar.paris))
        let context = try #require(estimate.context)
        try #require(context.phase == .luteal)
        try #require(context.previousLutealPhases.count == 3)
        return context
    }

    /// `count` nuits avant `day` : dans la phase lutéale du plus ancien cycle, SDNN 30 ms et FC 62 ; dans celles des deux
    /// derniers, 45 ms et 56 ; ailleurs, 60 ms et 50.
    func history(_ count: Int, before day: Date, cycle: CycleContext) -> [NightSample] {
        (1...count).map { age in
            let night = TestCalendar.shift(day, by: -age)
            let phase = cycle.previousLutealPhases.firstIndex { $0.contains(night) }
            let (sdnn, bpm): (Double, Double) = switch phase {
            case 0: (30, 62)
            case .some: (45, 56)
            case nil: (60, 50)
            }
            return NightSample(day: night, sdnnMs: sdnn, sdnnSampleCount: 4, restingHeartRate: bpm,
                               restingHeartRateSource: .appleNearWake, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        }
    }

    func result(on day: Date, nights: Int, cycle: CycleContext) throws -> RecoveryResult {
        let today = NightSample(day: day, sdnnMs: 46, sdnnSampleCount: 4, restingHeartRate: 56,
                                restingHeartRateSource: .appleNearWake, sleep: .init(asleepMinutes: 480, deepMinutes: 96))
        let outcome = calculator.compute(day: day, today: today, history: history(nights, before: day, cycle: cycle), cycle: cycle)
        guard case .measured(let result) = outcome else { throw Unexpected() }
        return result
    }

    func restingBaseline(_ result: RecoveryResult) -> Double? {
        result.factors.first { $0.factor == .restingHeartRate }?.baselineValue
    }

    /// Cycles de 28 jours, 60 nuits (le défaut de #278) : au jour 17, les deux dernières phases lutéales sont entières ; au jour
    /// 30, il ne reste que 3 nuits de l'avant-dernière, et la référence a déjà changé ; au jour 34, elle n'en a plus aucune et le
    /// calcul repasse sur les 14 derniers jours.
    @Test func sixtyNightsLoseTheOlderLutealPhaseDuringThePhase() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        let atDay17 = TestCalendar.shift(lateDay, by: -17)
        let atDay30 = TestCalendar.shift(lateDay, by: -4)
        let day17 = try result(on: atDay17, nights: 60, cycle: context(flow, on: atDay17))
        let day30 = try result(on: atDay30, nights: 60, cycle: context(flow, on: atDay30))
        let day34 = try result(on: lateDay, nights: 60, cycle: context(flow, on: lateDay))
        #expect(day17.insight?.hrvBaselineNights == 26)
        #expect(day30.insight?.hrvBaselineNights == 16)
        #expect(day34.insight?.cycle?.hrvComparedToCycles == false)
        #expect(day34.insight?.cycle?.restingHeartRateComparedToCycles == false)
    }

    /// Cycles de 28 jours, 100 nuits : la même référence aux jours 17, 30 et 34, faite des deux derniers cycles.
    @Test func aHundredNightsKeepTheSameBaselineThroughThePhase() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        for day in [TestCalendar.shift(lateDay, by: -17), TestCalendar.shift(lateDay, by: -4), lateDay] {
            let result = try result(on: day, nights: 100, cycle: context(flow, on: day))
            #expect(result.insight?.cycle == CycleInsight(phase: .luteal, hrvComparedToCycles: true,
                                                          restingHeartRateComparedToCycles: true))
            #expect(result.insight?.hrvBaselineNights == 26, "Les deux dernières phases lutéales, 13 nuits chacune")
            #expect(restingBaseline(result) == 56)
        }
    }

    /// Cycles de 32 jours : au jour 34, la plus ancienne phase est déjà sortie de 60 nuits ; 100 nuits la gardent.
    @Test func thirtyTwoDayCyclesNeedMoreThanSixtyNights() throws {
        let flow = flowDays(length: 32, lateCycleDay: 34)
        let early = TestCalendar.shift(lateDay, by: -12)
        let lateWithSixty = try result(on: lateDay, nights: 60, cycle: context(flow, on: lateDay))
        #expect(lateWithSixty.insight?.cycle?.hrvComparedToCycles == false)
        for day in [early, lateDay] {
            let result = try result(on: day, nights: 100, cycle: context(flow, on: day))
            #expect(result.insight?.cycle?.hrvComparedToCycles == true)
            #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == true)
            #expect(restingBaseline(result) == 56)
        }
    }

    /// Un historique plus long ne fait pas entrer un troisième cycle : la référence reste celle des deux derniers.
    @Test func olderCyclesStayOutOfTheBaseline() throws {
        let flow = flowDays(length: 28, lateCycleDay: 34)
        let result = try result(on: lateDay, nights: 120, cycle: context(flow, on: lateDay))
        #expect(result.insight?.hrvBaselineNights == 26)
        #expect(restingBaseline(result) == 56)
        #expect(try RecoveryCalculator.lutealBaselinePhases(of: context(flow, on: lateDay), calendar: TestCalendar.paris).count == 2)
    }

    /// Des règles non notées il y a environ trois mois : un « cycle » de 56 jours, écarté de la moyenne. La phase lutéale
    /// d'avant l'oubli n'est pas celle de l'avant-dernier cycle : elle ne fait jamais la ligne de base. Sans cette règle, avec les
    /// 110 jours lus, elle en faisait partie au jour 16 (11 nuits) et plus du tout au jour 27, et le score sautait en pleine phase.
    @Test func aForgottenPeriodKeepsTheSameBaselineThroughThePhase() throws {
        // Le cycle en cours a commencé 34 jours avant `lateDay` ; les règles d'il y a 56 jours n'ont pas été notées.
        let currentStart = TestCalendar.shift(lateDay, by: -34)
        let flow = [0, 28, 84, 112].flatMap { ago in (0..<5).map { TestCalendar.shift(currentStart, by: -ago + $0) } }
        for cycleDay in 16...35 {
            let day = TestCalendar.shift(currentStart, by: cycleDay - 1)
            let estimate = try #require(CycleEstimator.estimate(flowDays: flow, on: day, calendar: TestCalendar.paris))
            let cycle = try #require(estimate.context)
            #expect(cycle.phase == .luteal, "Jour \(cycleDay)")
            #expect(cycle.previousLutealPhases.count == 2)
            #expect(RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: TestCalendar.paris).count == 1, "Jour \(cycleDay)")
            let result = try result(on: day, nights: 110, cycle: cycle)
            #expect(result.insight?.cycle?.hrvComparedToCycles == false, "Jour \(cycleDay)")
            #expect(result.insight?.cycle?.restingHeartRateComparedToCycles == false, "Jour \(cycleDay)")
        }
    }
}
