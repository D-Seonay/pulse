import Foundation
import PulseDomain
import PulseServices
import Testing

/// Saving and ending a training break from the Planning service, and what the week and the catch-up offer make of it.
struct PlanningServiceBreakTests {
    private typealias Fixture = PlanningFixtures
    private let profiles = InMemoryProfileRepository()
    private let programs = InMemoryProgramRepository()
    private let workouts = InMemoryWorkoutRepository()
    private let scheduled = InMemoryScheduledDayRepository(calendar: TestClock.calendar)
    private let service: PlanningService

    init() {
        service = PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduled,
                                  calendar: TestClock.calendar, now: { TestClock.date("2026-11-18T12:00") })
    }

    private func setUp() async throws {
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(restWeekdays: [.sunday], onboardingCompletedAt: TestClock.date("2026-10-01T08:00"),
                                            activeProgramID: Fixture.programID))
    }

    private func pause(_ first: String, _ last: String, reason: TrainingBreakReason = .illness) -> TrainingBreak {
        TrainingBreak(reason: reason, firstDay: TestClock.date("\(first)T15:00"), lastDay: TestClock.date("\(last)T15:00"),
                      createdAt: TestClock.date("2026-11-18T12:00"))
    }

    @Test func aSavedBreakPausesTheWeekAndStopsTheCatchUpOffer() async throws {
        try await setUp()
        #expect(try await service.catchUpOffer() != nil, "Tuesday's Pull was missed")
        try await service.setBreak(pause("2026-11-17", "2026-11-20"))
        let saved = try #require(try await profiles.load()?.trainingBreaks.first)
        #expect(saved.firstDay == TestClock.date("2026-11-17T00:00") && saved.lastDay == TestClock.date("2026-11-20T00:00"))
        let days = try await service.overview().days
        #expect(days.map(\.state) == [.missed, .paused, .paused, .paused, .paused, .rest, .mandatoryRest])
        #expect(try await service.catchUpOffer() == nil)
    }

    @Test func aBreakNeverEndsBeforeItStartsNorLastsTooLong() async throws {
        try await setUp()
        try await service.setBreak(pause("2026-11-20", "2026-11-18"))
        #expect(try await profiles.load()?.trainingBreaks.first?.lastDay == TestClock.date("2026-11-20T00:00"))
        try await service.setBreak(pause("2026-12-01", "2027-06-01"))
        let long = try #require(try await profiles.load()?.trainingBreaks.last)
        let days = TestClock.calendar.dateComponents([.day], from: long.firstDay, to: long.lastDay).day
        #expect(days == UserProfile.maximumBreakDays - 1)
    }

    @Test func endingABreakBringsTodayBack() async throws {
        try await setUp()
        try await service.setBreak(pause("2026-11-17", "2026-11-20"))
        let id = try #require(try await profiles.load()?.trainingBreaks.first?.id)
        try await service.endBreak(id)
        #expect(try await profiles.load()?.trainingBreaks.first?.lastDay == TestClock.date("2026-11-17T00:00"))
        let days = try await service.overview().days
        #expect(days.prefix(3).map(\.state) == [.missed, .paused, .planned])
    }

    @Test func withoutAProfileNothingIsSaved() async throws {
        await #expect(throws: PlanningError.noProfile) {
            try await service.setBreak(pause("2026-11-17", "2026-11-20"))
        }
    }
}
