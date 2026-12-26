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

/// 60 mornings; evenings 0, 4, 8… (every 4 days) are tagged alcohol, and the next day has a low HRV and a high resting heart rate.
private func alcoholScenario(taggedEvenings: Int = 12) -> (entries: [JournalEntry], recoveries: [DailyRecovery]) {
    let evenings = (0..<taggedEvenings).map { $0 * 4 }
    let mornings = Set(evenings.map { $0 + 1 })
    let recoveries = (0..<60).map { offset in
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
    #expect(alcohol.taggedCount == 12 && alcohol.otherCount == 48)
    let hrv = try #require(alcohol.effects.first { $0.metric == .hrv })
    #expect(hrv.relativeChange < -0.15 && hrv.isNotable && hrv.isUnfavorable)
    let rhr = try #require(alcohol.effects.first { $0.metric == .restingHeartRate })
    #expect(rhr.relativeChange > 0 && rhr.isNotable && rhr.isUnfavorable)
    // Sleep and score do not move: « peu d'effet ».
    let sleep = try #require(alcohol.effects.first { $0.metric == .sleep })
    #expect(!sleep.isNotable && sleep.effectSize == 0)
    #expect(alcohol.notableEffects.first?.metric == .hrv || alcohol.notableEffects.first?.metric == .restingHeartRate)
}

@Test func belowTheMinimumNothingIsCompared() throws {
    let scenario = alcoholScenario(taggedEvenings: 9)
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.taggedCount == 9 && !impact.hasEnoughData && impact.effects.isEmpty)
}

/// A tag worn every evening has no control group.
@Test func aTagEveryEveningHasNoComparison() throws {
    let recoveries = (1...20).map { recovery($0, hrv: 50) }
    let entries = (0..<20).map { entry($0, [.stress]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    #expect(impact.taggedCount == 20 && impact.otherCount == 0 && !impact.hasEnoughData)
}

/// Mornings without a measurement (journal filled in, watch forgotten) and estimated mornings do not count.
@Test func missingAndEstimatedMorningsAreSkipped() throws {
    var scenario = alcoholScenario(taggedEvenings: 12)
    scenario.recoveries.removeAll { $0.day == day(1) }
    scenario.recoveries = scenario.recoveries.map { $0.day == day(5) ? recovery(5, hrv: 40, estimated: true) : $0 }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.taggedCount == 10 && impact.hasEnoughData)
}

/// A measurement gap missing on one side (no HRV on the tagged mornings) is not compared, the others are.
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

/// Comparable tags come before those that lack data, the most marked first.
@Test func comparableTagsComeFirst() {
    var scenario = alcoholScenario()
    scenario.entries += [entry(2, [.nap]), entry(6, [.nap])]
    let impacts = TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries, calendar: calendar)
    #expect(impacts.map(\.factor) == [.journal(.alcohol), .journal(.nap)])
    #expect(impacts.last?.taggedCount == 2)
}

@Test func identicalOtherMorningsMakeAnyDifferenceNotable() throws {
    let recoveries = (0..<40).map { offset in recovery(offset, hrv: offset % 4 == 1 ? 45 : 50) }
    let entries = stride(from: 0, to: 40, by: 4).map { entry($0, [.lateMeal]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(hrv.isNotable && hrv.effectSize < 0)
    #expect(abs(hrv.relativeChange - -0.1) < 0.0001)
}

// MARK: - Effectif et erreur type (#200)

/// 5 next days are no longer enough: chance alone crosses the threshold too often. Nothing is compared before 10.
@Test func fiveMorningsAreNotEnoughToCompare() throws {
    #expect(TagImpactAnalyzer.minimumCount == 10)
    let scenario = alcoholScenario(taggedEvenings: 5)
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.taggedCount == 5 && !impact.hasEnoughData && impact.effects.isEmpty && impact.notableEffects.isEmpty)
}

/// 10 very scattered next days, with no real effect: the mean departs by more than half the usual variability (the old
/// threshold), but by much less than two standard errors. The gap is not called clear.
@Test func aNoisySmallSampleIsNotAClearEffect() throws {
    let noisy: [Double] = [30, 70, 35, 65, 40, 60, 45, 62, 38, 85]
    let recoveries = (0..<40).map { offset in
        offset % 4 == 1 ? recovery(offset, hrv: noisy[offset / 4]) : recovery(offset, hrv: offset.isMultiple(of: 2) ? 45 : 55)
    }
    let entries = stride(from: 0, to: 40, by: 4).map { entry($0, [.alcohol]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(impact.hasEnoughData && hrv.taggedCount == 10)
    #expect(abs(hrv.effectSize) >= TagImpactAnalyzer.notableEffectSize, "the old threshold would have called it clear")
    #expect(abs(hrv.taggedMean - hrv.otherMean) < TagImpactAnalyzer.notableStandardErrors * hrv.standardError)
    #expect(!hrv.isNotable && impact.notableEffects.isEmpty)
}

/// A large sample with a real effect: the gap is well beyond two standard errors, it is clear.
@Test func aLargeSampleWithARealEffectIsClear() throws {
    let recoveries = (0..<88).map { offset in
        offset % 4 == 1 ? recovery(offset, hrv: 43 + Double(offset % 5)) : recovery(offset, hrv: 49 + Double(offset % 7))
    }
    let entries = stride(from: 0, to: 88, by: 4).map { entry($0, [.alcohol]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).first)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(hrv.taggedCount == 22 && hrv.standardError > 0)
    #expect(abs(hrv.taggedMean - hrv.otherMean) >= 2 * hrv.standardError)
    #expect(hrv.isNotable && hrv.isUnfavorable)
}

/// An incomplete night (under 3 h recorded, #197) is not a sleep measure for the journal.
@Test func anIncompleteNightIsNotASleepMeasure() {
    #expect(TagImpactMetric.sleep.value(of: recovery(0, hrv: 50, sleep: 20)) == nil)
    #expect(TagImpactMetric.sleep.value(of: recovery(0, hrv: 50, sleep: 180)) == 180)
    #expect(TagImpactMetric.hrv.value(of: recovery(0, hrv: 50, sleep: 20)) == 50)
}

// MARK: - Logged evenings (#143)

/// From 10 logged evenings without the tag (« Rien de particulier » included), only they serve as comparison: a forgotten
/// alcohol evening, not logged, no longer dilutes the gap.
@Test func loggedEveningsBecomeTheComparisonGroup() throws {
    var scenario = alcoholScenario()
    // Untagged, unlogged mornings have an HRV as low as the days after alcohol: they would dilute the gap.
    let calm = Array(stride(from: 2, to: 44, by: 4))
    let taggedMornings = Set(scenario.entries.map { calendar.dateComponents([.day], from: start, to: $0.day).day! + 1 })
    scenario.recoveries = scenario.recoveries.map { morning in
        let offset = calendar.dateComponents([.day], from: start, to: morning.day).day!
        if taggedMornings.contains(offset) { return morning }
        return calm.contains(offset - 1) ? recovery(offset, hrv: 52) : recovery(offset, hrv: 41)
    }
    scenario.entries += calm.map { entry($0, [.nothing]) }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: scenario.entries, recoveries: scenario.recoveries,
                                                         calendar: calendar).first)
    #expect(impact.comparison == .loggedEvenings && impact.otherCount == 11)
    let hrv = try #require(impact.effects.first { $0.metric == .hrv })
    #expect(hrv.isNotable && hrv.relativeChange < -0.15)
}

@Test func nothingHasNoImpactOfItsOwn() {
    let recoveries = (0..<30).map { recovery($0, hrv: 50) }
    let entries = (0..<20).map { entry($0, [.nothing]) }
    #expect(TagImpactAnalyzer.impacts(entries: entries, recoveries: recoveries, calendar: calendar).isEmpty)
}

// MARK: - Detected tags (#144)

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
    let lateEvenings = stride(from: 0, to: 48, by: 4).map { $0 }
    let sessions = lateEvenings.map { session($0, hour: 20) }
    let recoveries = (0..<60).map { offset in
        lateEvenings.contains(offset - 1) ? recovery(offset, hrv: 40 + Double(offset % 3)) : recovery(offset, hrv: 50 + Double(offset % 5))
    }
    let impact = try #require(TagImpactAnalyzer.impacts(entries: [], sessions: sessions, recoveries: recoveries,
                                                         calendar: calendar).first)
    #expect(impact.factor == .detected(.lateWorkout) && impact.taggedCount == 12 && impact.hasEnoughData)
    #expect(impact.effects.first { $0.metric == .hrv }?.isUnfavorable == true)
}

// MARK: - Last evening (#145)

@Test func notableKeepsOnlyLastEveningFactorsWithAClearEffect() {
    let scenario = alcoholScenario()
    var entries = scenario.entries
    entries.append(entry(58, [.alcohol, .nap]))
    let impacts = TagImpactAnalyzer.impacts(entries: entries, recoveries: scenario.recoveries, calendar: calendar)
    let last = TagImpactAnalyzer.notable(impacts, on: day(58), entries: entries, sessions: [], calendar: calendar)
    #expect(last.map(\.factor) == [.journal(.alcohol)])
    #expect(TagImpactAnalyzer.notable(impacts, on: day(57), entries: entries, sessions: [], calendar: calendar).isEmpty)
}
// swiftlint:enable force_unwrapping

/// An activity is a hard session for its effort only: a long golf round or hike at an easy effort is not.
@Test func activitiesAreHardForTheirEffortOnly() {
    let tags = DetectedTag.evenings(of: [
        session(0, hour: 9, minutes: 240, kind: .activity, rpe: 3),
        session(1, hour: 10, minutes: 60, kind: .activity, rpe: 9)
    ], calendar: calendar)
    #expect(tags[day(0)] == nil)
    #expect(tags[day(1)] == [.hardSession])
}
