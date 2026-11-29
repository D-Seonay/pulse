// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}()
private let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!

private func day(_ offset: Int) -> Date {
    calendar.date(byAdding: .day, value: offset, to: start)!
}

private func recovery(_ offset: Int, hrv: Double, rhr: Double = 55, sleep: Int = 450, score: Double = 70,
                      estimated: Bool = false) -> DailyRecovery {
    DailyRecovery(day: day(offset), score: score, category: .normal, isEstimated: estimated, sdnnMs: hrv, restingHeartRate: rhr,
                  asleepMinutes: sleep, calibration: .ready, createdAt: start, updatedAt: start)
}

private func entry(_ offset: Int, _ tags: [JournalTag]) -> JournalEntry {
    JournalEntry(day: day(offset), tags: tags, createdAt: start, updatedAt: start)
}

/// 30 matins ; les soirées 0, 4, 8… (tous les 4 jours) sont taguées alcool, et leur lendemain a une VFC basse et une FC haute.
private func alcoholScenario(taggedEvenings: Int = 6) -> (entries: [JournalEntry], recoveries: [DailyRecovery]) {
    let evenings = (0..<taggedEvenings).map { $0 * 4 }
    let mornings = Set(evenings.map { $0 + 1 })
    let recoveries = (0..<30).map { offset in
        mornings.contains(offset)
            ? recovery(offset, hrv: 40 + Double(offset % 3), rhr: 60)
            : recovery(offset, hrv: 50 + Double(offset % 5), rhr: 54 + Double(offset % 2))
    }
    return (evenings.map { entry($0, [.alcohol]) }, recoveries)
}

@Test func taggedEveningsLowerTheNextMorningAgainstOtherMornings() throws {
    let scenario = alcoholScenario()
    let impacts = TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries, calendar: calendar)
    let alcohol = try #require(impacts.first)
    #expect(alcohol.factor == .journal(.alcohol) && alcohol.hasEnoughData && alcohol.comparison == .allMornings)
    #expect(alcohol.taggedCount == 6 && alcohol.otherCount == 24)
    let hrv = try #require(alcohol.effects.first { $0.metric == .hrv })
    #expect(hrv.relativeChange < -0.15 && hrv.isNotable && hrv.isUnfavorable)
    let rhr = try #require(alcohol.effects.first { $0.metric == .restingHeartRate })
    #expect(rhr.relativeChange > 0 && rhr.isNotable && rhr.isUnfavorable)
    // Le sommeil et le score ne bougent pas : « peu d'effet ».
    let sleep = try #require(alcohol.effects.first { $0.metric == .sleep })
    #expect(!sleep.isNotable && sleep.effectSize == 0)
    #expect(alcohol.notableEffects.first?.metric == .hrv || alcohol.notableEffects.first?.metric == .restingHeartRate)
}

@Test func belowTheMinimumNothingIsCompared() throws {
    let scenario = alcoholScenario(taggedEvenings: 4)
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.taggedCount == 4 && !impact.hasEnoughData && impact.effects.isEmpty)
}

/// Un tag porté tous les soirs n'a pas de groupe témoin.
@Test func aTagEveryEveningHasNoComparison() throws {
    let recoveries = (1...20).map { recovery($0, hrv: 50) }
    let entries = (0..<20).map { entry($0, [.stress]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    #expect(impact.taggedCount == 20 && impact.otherCount == 0 && !impact.hasEnoughData)
}

/// Les matins sans mesure (journal rempli, montre oubliée) et les matins estimés ne comptent pas.
@Test func missingAndEstimatedMorningsAreSkipped() throws {
    var scenario = alcoholScenario(taggedEvenings: 7)
    scenario.recoveries.removeAll { $0.day == day(1) }
    scenario.recoveries = scenario.recoveries.map { $0.day == day(5) ? recovery(5, hrv: 40, estimated: true) : $0 }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.taggedCount == 5 && impact.hasEnoughData)
}

/// Un écart de mesure qui manque d'un côté (pas de VFC les matins tagués) n'est pas comparé, les autres le sont.
@Test func aMetricMissingOnOneSideIsLeftOut() throws {
    var scenario = alcoholScenario()
    let mornings = Set(scenario.entries.map { calendar.date(byAdding: .day, value: 1, to: $0.day)! })
    scenario.recoveries = scenario.recoveries.map { morning in
        guard mornings.contains(morning.day) else { return morning }
        var bare = morning
        bare.sdnnMs = nil
        return bare
    }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.hasEnoughData && !impact.effects.contains { $0.metric == .hrv })
    #expect(impact.effects.contains { $0.metric == .restingHeartRate })
}

/// Les tags comparables passent avant ceux qui manquent de données, le plus marqué d'abord.
@Test func comparableTagsComeFirst() {
    var scenario = alcoholScenario()
    scenario.entries += [entry(2, [.nap]), entry(6, [.nap])]
    let impacts = TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries, calendar: calendar)
    #expect(impacts.map(\.factor) == [.journal(.alcohol), .journal(.nap)])
    #expect(impacts.last?.taggedCount == 2)
}

@Test func identicalOtherMorningsMakeAnyDifferenceNotable() throws {
    let recoveries = (0..<20).map { offset in recovery(offset, hrv: offset % 4 == 1 ? 45 : 50) }
    let entries = stride(from: 0, to: 20, by: 4).map { entry($0, [.lateMeal]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(hrv.isNotable && hrv.effectSize < 0)
    #expect(abs(hrv.relativeChange - -0.1) < 0.0001)
}

// MARK: - Soirées notées (#143)

/// Dès 5 soirées notées sans le tag (« Rien de particulier » compris), elles seules servent de comparaison : une soirée
/// alcool oubliée, non notée, ne dilue plus l'écart.
@Test func loggedEveningsBecomeTheComparisonGroup() throws {
    var scenario = alcoholScenario()
    // Les matins non tagués non notés ont une VFC aussi basse que les lendemains d'alcool : ils dilueraient l'écart.
    let calm = [2, 6, 10, 14, 18, 22]
    scenario.recoveries = scenario.recoveries.map { morning in
        let offset = calendar.dateComponents([.day], from: start, to: morning.day).day!
        if [1, 5, 9, 13, 17, 21].contains(offset) { return morning }
        return calm.contains(offset - 1) ? recovery(offset, hrv: 52) : recovery(offset, hrv: 41)
    }
    scenario.entries += calm.map { entry($0, [.nothing]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.comparison == .loggedEvenings && impact.otherCount == 6)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(hrv.isNotable && hrv.relativeChange < -0.15)
}

@Test func nothingHasNoImpactOfItsOwn() {
    let recoveries = (0..<30).map { recovery($0, hrv: 50) }
    let entries = (0..<20).map { entry($0, [.nothing]) }
    #expect(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).isEmpty)
}

// MARK: - Tags détectés (#144)

private func session(_ offset: Int, hour: Int, minutes: Double = 60, kind: SessionKind = .strength, rpe: Double? = nil,
                     meters: Double? = nil, status: SessionStatus = .completed) -> WorkoutSession {
    let begin = calendar.date(byAdding: .hour, value: hour, to: day(offset))!
    return WorkoutSession(startedAt: begin, endedAt: begin.addingTimeInterval(minutes * 60), kind: kind, source: .pulse,
                          status: status, title: "Séance", overallRPE: rpe, durationMinutes: minutes, distanceMeters: meters,
                          createdAt: start, updatedAt: start)
}

@Test func sessionsAreTaggedByTheirEvening() {
    let tags = DetectedTag.evenings(of: [
        session(0, hour: 19, minutes: 75),                              // finit à 20 h 15 : tardive
        session(1, hour: 18, minutes: 45, rpe: 9),                      // grosse séance, finie à 18 h 45
        session(2, hour: 9, minutes: 100, kind: .run, meters: 12_000),  // longue course par la durée
        session(3, hour: 23, minutes: 90),                              // finit après minuit : tardive et longue
        session(4, hour: 21, status: .abandoned),                       // abandonnée : ignorée
        session(5, hour: 7, kind: .run, meters: 15_000)                 // longue course par la distance
    ], calendar: calendar)
    #expect(tags[day(0)] == [.lateWorkout])
    #expect(tags[day(1)] == [.hardSession])
    #expect(tags[day(2)] == [.longRun])
    #expect(tags[day(3)] == [.lateWorkout])
    #expect(tags[day(4)] == nil)
    #expect(tags[day(5)] == [.longRun])
}

@Test func detectedTagsAreComparedLikeJournalTags() throws {
    let lateEvenings = stride(from: 0, to: 24, by: 4).map { $0 }
    let sessions = lateEvenings.map { session($0, hour: 20) }
    let recoveries = (0..<30).map { offset in
        lateEvenings.contains(offset - 1) ? recovery(offset, hrv: 40 + Double(offset % 3)) : recovery(offset, hrv: 50 + Double(offset % 5))
    }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: [], sessions: sessions, recoveries: recoveries,
                                                         calendar: calendar).first)
    #expect(impact.factor == .detected(.lateWorkout) && impact.taggedCount == 6 && impact.hasEnoughData)
    #expect(impact.effects.first { $0.metric == .hrv }?.isUnfavorable == true)
}

// MARK: - Soirée d'hier (#145)

@Test func notableKeepsOnlyLastEveningFactorsWithAClearEffect() {
    let scenario = alcoholScenario()
    var entries = scenario.entries
    entries.append(entry(28, [.alcohol, .nap]))
    let impacts = TagImpactAnalyzer.impacts(entries: entries, recoveries: scenario.recoveries, calendar: calendar)
    let last = TagImpactAnalyzer.notable(impacts, on: day(28), entries: entries, sessions: [], calendar: calendar)
    #expect(last.map(\.factor) == [.journal(.alcohol)])
    #expect(TagImpactAnalyzer.notable(impacts, on: day(27), entries: entries, sessions: [], calendar: calendar).isEmpty)
}
// swiftlint:enable force_unwrapping
