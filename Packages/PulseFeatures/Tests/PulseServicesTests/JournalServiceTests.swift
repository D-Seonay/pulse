// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}()
/// Le 20 novembre 2026, 8 h.
private let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 8))!
private let today = calendar.startOfDay(for: now)

private func day(_ offset: Int) -> Date {
    calendar.date(byAdding: .day, value: offset, to: today)!
}

private func recovery(_ offset: Int, hrv: Double = 50) -> DailyRecovery {
    DailyRecovery(day: day(offset), score: 70, category: .normal, isEstimated: false, sdnnMs: hrv, restingHeartRate: 55,
                  asleepMinutes: 450, calibration: .ready, createdAt: now, updatedAt: now)
}

private struct Fixture {
    let journal = InMemoryJournalRepository(calendar: calendar)
    let recovery = InMemoryRecoveryRepository(calendar: calendar)
    let workouts = InMemoryWorkoutRepository()

    var service: JournalService {
        JournalService(journal: journal, recovery: recovery, workouts: workouts, calendar: calendar, now: { now })
    }
}

@Test func lastEveningIsYesterdayMidnight() {
    #expect(Fixture().service.lastEvening() == day(-1))
}

@Test func savingTagsKeepsOneEntryPerDayAndEmptyRemovesIt() async throws {
    let fixture = Fixture()
    let service = fixture.service
    let first = try #require(try await service.save(day: day(-1).addingTimeInterval(3_600), tags: [.alcohol], note: nil))
    let second = try #require(try await service.save(day: day(-1), tags: [.stress, .alcohol], note: "  Pot de départ "))
    #expect(second.id == first.id && second.createdAt == first.createdAt)
    #expect(try await service.entry(for: day(-1)) == JournalEntry(id: first.id, day: day(-1), tags: [.alcohol, .stress],
                                                                    note: "Pot de départ", createdAt: now, updatedAt: now))
    #expect(try await service.save(day: day(-1), tags: [], note: " ") == nil)
    #expect(try await service.entry(for: day(-1)) == nil)
}

@Test func carnetJoinsEachDayNewestFirstWithoutEmptyDays() async throws {
    let fixture = Fixture()
    try await fixture.recovery.save(recovery(0))
    try await fixture.recovery.save(recovery(-2))
    try await fixture.recovery.save(CheckIn(day: day(-2), answers: CheckInAnswers(sleep: 3, pain: 4, motivation: 2), score: 72,
                                            createdAt: now, updatedAt: now))
    let done = WorkoutSession(startedAt: day(-2).addingTimeInterval(18 * 3_600), kind: .strength, source: .pulse,
                              status: .completed, title: "Push", note: "Bonne séance", tonnageKg: 8_000, createdAt: now,
                              updatedAt: now)
    let abandoned = WorkoutSession(startedAt: day(-3).addingTimeInterval(18 * 3_600), kind: .strength, source: .pulse,
                                   status: .abandoned, title: "Pull", createdAt: now, updatedAt: now)
    try await fixture.workouts.save(done)
    try await fixture.workouts.save(abandoned)
    try await fixture.service.save(day: day(-2), tags: [.lateMeal], note: nil)
    let page = try await fixture.service.carnet()
    #expect(page.days.map(\.day) == [day(0), day(-2)])
    #expect(page.to == day(1) && page.from == day(-29))
    let busy = page.days[1]
    #expect(busy.recovery?.score == 70 && busy.checkIn?.score == 72 && busy.sessions.map(\.title) == ["Push"])
    #expect(busy.journal?.tags == [.lateMeal])
}

@Test func carnetPagesFollowEachOther() async throws {
    let fixture = Fixture()
    try await fixture.recovery.save(recovery(-40))
    let first = try await fixture.service.carnet()
    #expect(first.days.isEmpty)
    let second = try await fixture.service.carnet(endingBefore: first.from)
    #expect(second.to == first.from && second.days.map(\.day) == [day(-40)])
}

/// Les soirées taguées des 90 derniers jours sont reliées au matin suivant, y compris le matin d'aujourd'hui.
@Test func impactsReadTheLastNinetyDays() async throws {
    let fixture = Fixture()
    for offset in -44...0 {
        let tagged = offset % 4 == 0
        try await fixture.recovery.save(recovery(offset, hrv: tagged ? 40 : 50 + Double(offset % 3)))
        if tagged { try await fixture.service.save(day: day(offset - 1), tags: [.alcohol], note: nil) }
    }
    try await fixture.service.save(day: day(-200), tags: [.alcohol], note: nil)
    let impact = try #require(try await fixture.service.impacts().first)
    #expect(impact.factor == .journal(.alcohol) && impact.taggedCount == 12 && impact.otherCount == 33)
    #expect(impact.effects.first { $0.metric == .hrv }?.isUnfavorable == true)
}

/// Hier soir : alcool (écart net connu) et sieste (pas assez de soirées) ; seul l'alcool remonte dans « Pourquoi ».
@Test func lastEveningImpactsKeepTheNotableFactorsOfYesterday() async throws {
    let fixture = Fixture()
    for offset in -44...0 {
        let tagged = offset % 4 == 0
        try await fixture.recovery.save(recovery(offset, hrv: tagged ? 40 : 50 + Double(offset % 3)))
        if tagged { try await fixture.service.save(day: day(offset - 1), tags: [.alcohol], note: nil) }
    }
    try await fixture.service.save(day: day(-1), tags: [.alcohol, .nap], note: nil)
    let last = try await fixture.service.lastEveningImpacts()
    #expect(last.map(\.factor) == [.journal(.alcohol)])
}

/// Une séance finie tard compte comme tag détecté, sans rien saisir.
@Test func lateSessionsCountAsDetectedTags() async throws {
    let fixture = Fixture()
    for offset in -44...0 {
        let late = offset % 4 == 0
        try await fixture.recovery.save(recovery(offset, hrv: late ? 40 : 50 + Double(offset % 3)))
        if late {
            let begin = day(offset - 1).addingTimeInterval(20 * 3_600)
            try await fixture.workouts.save(WorkoutSession(startedAt: begin, endedAt: begin.addingTimeInterval(3_600), kind: .strength,
                                                           source: .pulse, status: .completed, title: "Push", createdAt: now,
                                                           updatedAt: now))
        }
    }
    let impact = try #require(try await fixture.service.impacts().first)
    #expect(impact.factor == .detected(.lateWorkout) && impact.taggedCount == 12 && impact.hasEnoughData)
}
// swiftlint:enable force_unwrapping
