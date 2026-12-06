import Foundation
import PulseDomain
import PulseServices
import Testing

/// La semaine datée suit le jour civil (#210) : après un vol vers l'ouest, une séance déplacée ou validée reste sur son jour.
/// La doublure en mémoire se comporte comme le dépôt SwiftData.
struct ScheduledDayTimeZoneTests {
    private typealias Fixture = PlanningFixtures
    private let profiles = InMemoryProfileRepository()
    private let programs = InMemoryProgramRepository()
    private let workouts = InMemoryWorkoutRepository()
    private let scheduled = InMemoryScheduledDayRepository(calendar: TestClock.calendar)

    private static let newYork: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private func service(in calendar: Calendar, now: Date) -> PlanningService {
        PlanningService(profiles: profiles, programs: programs, workouts: workouts, scheduledDays: scheduled, calendar: calendar,
                        now: { now })
    }

    private func midnight(_ day: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day)) ?? .distantPast
    }

    private func line(on date: Date, program: UUID? = Fixture.programID, title: String = "Legs", movedFrom: Date? = nil) -> ScheduledDay {
        ScheduledDay(date: date, programID: program, title: title, kind: .strength, status: .planned, movedFromDate: movedFrom,
                     moveReason: movedFrom == nil ? nil : .user, createdAt: .t0, updatedAt: .t0)
    }

    /// Jeudi et samedi échangés à Paris ; à New York, la course est toujours samedi, déplacée depuis jeudi, et jeudi est en repos.
    @Test func aSwapMadeInParisStaysOnItsDaysInNewYork() async throws {
        let (paris, newYork) = (TestClock.calendar, Self.newYork)
        try await programs.save(Fixture.program())
        try await profiles.save(UserProfile(restWeekdays: [.sunday], onboardingCompletedAt: TestClock.date("2026-10-01T08:00"),
                                            activeProgramID: Fixture.programID))
        try await service(in: paris, now: TestClock.date("2026-11-18T12:00")).swap(midnight(19, in: paris), midnight(21, in: paris))

        await scheduled.travel(to: newYork)
        let landed = try #require(newYork.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 20)))
        let overview = try await service(in: newYork, now: landed).overview()
        #expect(overview.days.map(\.date) == (16...22).map { midnight($0, in: newYork) })
        #expect(overview.days[3].routine == nil && overview.days[3].state == .rest)
        #expect(overview.days[5].routine?.name == "Endurance" && overview.days[5].movedFrom == midnight(19, in: newYork))
        #expect(overview.hasUserMoves)
        let saturday = try await service(in: newYork, now: landed).overrides(from: midnight(21, in: newYork), to: midnight(22, in: newYork))
        #expect(TodayPlanner.plan(program: Fixture.program(), on: midnight(21, in: newYork), calendar: newYork, overrides: saturday)
            .routineDay?.name == "Endurance")

        // Défaire l'échange depuis New York rend la semaine type : aucune ligne ne reste, à New York comme à Paris.
        try await service(in: newYork, now: landed).swap(midnight(21, in: newYork), midnight(19, in: newYork))
        #expect(try await scheduled.days(from: .distantPast, to: .distantFuture).isEmpty)
    }

    @Test func theDoubleReadsALineOnItsCivilDayAfterTravel() async throws {
        let (paris, newYork) = (TestClock.calendar, Self.newYork)
        let moved = line(on: midnight(27, in: paris), movedFrom: midnight(25, in: paris))
        try await scheduled.save(moved)
        await scheduled.travel(to: newYork)
        let read = try await scheduled.days(from: midnight(27, in: newYork), to: midnight(28, in: newYork))
        #expect(read.map(\.id) == [moved.id] && read.first?.date == midnight(27, in: newYork))
        #expect(read.first?.movedFromDate == midnight(25, in: newYork))
        #expect(try await scheduled.days(from: midnight(26, in: newYork), to: midnight(27, in: newYork)).isEmpty)
    }

    /// Une seule ligne par jour civil et par programme : la dernière enregistrée fait foi ; un autre programme garde la sienne.
    @Test func theDoubleKeepsTheLatestLineOfADayAndProgram() async throws {
        let paris = TestClock.calendar
        let other = UUID()
        let seeded = InMemoryScheduledDayRepository([line(on: midnight(27, in: paris), title: "Ancienne")], calendar: paris)
        try await seeded.save(line(on: midnight(27, in: paris), program: other, title: "Autre programme"))
        try await seeded.save(line(on: midnight(27, in: paris).addingTimeInterval(9 * 3_600), title: "Récente"))
        let read = try await seeded.days(from: midnight(27, in: paris), to: midnight(28, in: paris))
        #expect(Set(read.map(\.title)) == ["Récente", "Autre programme"])
        #expect(read.allSatisfy { $0.date == midnight(27, in: paris) })
    }

    /// Une ligne de l'utilisateur, ou validée, passe avant une ligne de règle enregistrée après elle, comme dans le dépôt SwiftData.
    @Test func theDoubleRanksUserAndValidatedLinesBeforeRuleLines() async throws {
        let paris = TestClock.calendar
        var rule = line(on: midnight(27, in: paris), title: "Règle")
        rule.moveReason = .antiInterferenceRestDay
        try await scheduled.save(line(on: midnight(27, in: paris), title: "Échange", movedFrom: midnight(26, in: paris)))
        try await scheduled.save(rule)
        #expect(try await scheduled.days(from: midnight(27, in: paris), to: midnight(28, in: paris)).map(\.title) == ["Échange"])

        var validated = line(on: midnight(28, in: paris), title: "Validée")
        validated.moveReason = .antiInterferenceAfterHeavyLegs
        validated.validatedManually = true
        var later = rule
        later.id = UUID()
        later.date = midnight(28, in: paris)
        try await scheduled.save(validated)
        try await scheduled.save(later)
        #expect(try await scheduled.days(from: midnight(28, in: paris), to: midnight(29, in: paris)).map(\.title) == ["Validée"])
    }
}
