import Foundation
import PulseDomain
import PulseServices
import Testing

/// Garde les appels de `onChange` ; l'actor rend la fermeture `@Sendable` sûre.
private actor ChangeLog {
    private(set) var calls: [(old: UserProfile, new: UserProfile)] = []
    func record(_ old: UserProfile, _ new: UserProfile) { calls.append((old, new)) }
}

struct SettingsServiceTests {
    private let now = TestClock.date("2026-11-21T12:00")
    private let earlier = TestClock.date("2026-11-01T12:00")
    private let profiles = InMemoryProfileRepository()
    private let log = ChangeLog()

    private var service: SettingsService {
        let now = now
        let log = log
        return SettingsService(profiles: profiles, now: { now }, onChange: { old, new in await log.record(old, new) })
    }

    @discardableResult
    private func seed(_ profile: UserProfile? = nil) async throws -> UserProfile {
        let value = profile ?? UserProfile(createdAt: earlier, updatedAt: earlier)
        try await profiles.save(value)
        return value
    }

    @Test func loadWithoutProfileThrows() async {
        await #expect(throws: SettingsError.noProfile) { try await service.load() }
        await #expect(throws: SettingsError.noProfile) { try await service.update { $0.firstName = "A" } }
    }

    @Test func updateWritesAndNotifiesOnce() async throws {
        let original = try await seed()

        let result = try await service.update { $0.firstName = "Mathéo" }

        let stored = try #require(try await profiles.load())
        #expect(stored.firstName == "Mathéo" && stored.updatedAt == now)
        #expect(result == stored)
        let calls = await log.calls
        #expect(calls.count == 1 && calls.first?.old == original && calls.first?.new == stored)
    }

    @Test func unchangedProfileIsNotWritten() async throws {
        let original = try await seed(UserProfile(firstName: "Mathéo", createdAt: earlier, updatedAt: earlier))

        let result = try await service.update { $0.firstName = "Mathéo" }

        #expect(result == original)
        #expect(try await profiles.load() == original)
        #expect(await log.calls.isEmpty)
    }

    @Test func invalidChangesAreRejected() async throws {
        let original = try await seed()
        let cases: [(@Sendable (inout UserProfile) -> Void, SettingsError)] = [
            ({ $0.heightCm = 0 }, .invalidHeight),
            ({ $0.upperIncrementKg = -2.5 }, .invalidIncrement),
            ({ $0.lowerIncrementKg = 0 }, .invalidIncrement),
            ({ $0.defaultRestSeconds = 75 }, .invalidRest),
            ({ $0.morningScoreDeadlineMinutes = 13 * 60 }, .invalidDeadline),
            ({ $0.availablePlatesKg = [] }, .invalidPlates),
            ({ $0.availablePlatesKg = [0, -5] }, .invalidPlates),
            ({ $0.barWeightKg = 0 }, .invalidPlates),
            ({ $0.setBarWeightKg(0, for: .ez) }, .invalidPlates),
            ({ $0.trapBarWeightKg = -5 }, .invalidPlates)
        ]

        for (change, error) in cases {
            await #expect(throws: error) { try await service.update(change) }
            #expect(try await profiles.load() == original)
        }
        #expect(await log.calls.isEmpty)
    }

    @Test func validEdgeValuesAreAccepted() async throws {
        try await seed()

        let result = try await service.update {
            $0.heightCm = 180
            $0.defaultRestSeconds = 180
            $0.morningScoreDeadlineMinutes = SettingsService.deadlineRange.lowerBound
        }

        #expect(result.heightCm == 180 && result.defaultRestSeconds == 180 && result.morningScoreDeadlineMinutes == 360)
        let cleared = try await service.update { $0.heightCm = nil; $0.morningScoreDeadlineMinutes = nil }
        #expect(cleared.heightCm == nil && cleared.morningScoreDeadlineMinutes == nil)
    }

    @Test func firstNameIsTrimmedAndEmptyBecomesNil() async throws {
        try await seed()

        let trimmed = try await service.update { $0.firstName = "  Mathéo \n" }
        #expect(trimmed.firstName == "Mathéo")

        let emptied = try await service.update { $0.firstName = "   " }
        #expect(emptied.firstName == nil)
        #expect(try await profiles.load()?.firstName == nil)
    }

    @Test func platesAreSortedDescending() async throws {
        try await seed()

        let result = try await service.update { $0.availablePlatesKg = [2.5, 0, 20, 1.25, 10] }

        #expect(result.availablePlatesKg == [20, 10, 2.5, 1.25])
    }

    @Test func concurrentUpdatesDoNotInterleave() async throws {
        try await seed()
        let service = service

        async let first = service.update { $0.firstName = "Mathéo" }
        async let second = service.update { $0.theme = .amethyst }
        _ = try await (first, second)

        let stored = try #require(try await profiles.load())
        #expect(stored.firstName == "Mathéo" && stored.theme == .amethyst)
        let calls = await log.calls
        #expect(calls.count == 2 && calls[1].old == calls[0].new)
    }

    @Test func onlyChangedFieldsAreValidated() async throws {
        try await seed(UserProfile(heightCm: 95, createdAt: earlier, updatedAt: earlier))

        let renamed = try await service.update { $0.firstName = "Mathéo" }
        #expect(renamed.firstName == "Mathéo" && renamed.heightCm == 95)

        await #expect(throws: SettingsError.invalidHeight) { try await service.update { $0.heightCm = 96 } }
        #expect(try await profiles.load()?.heightCm == 95)
    }

    @Test func sleepGoalMustBeAQuarterHourBetweenSixAndTenHours() async throws {
        let original = try await seed()
        for bad in [345, 615, 367] {
            await #expect(throws: SettingsError.invalidSleepGoal) { try await service.update { $0.sleepGoalMinutes = bad } }
            #expect(try await profiles.load() == original)
        }
        #expect(await log.calls.isEmpty)

        for good in [360, 600, 450] {
            let result = try await service.update { $0.sleepGoalMinutes = good }
            #expect(result.sleepGoalMinutes == good)
        }
        let cleared = try await service.update { $0.sleepGoalMinutes = nil }
        #expect(cleared.sleepGoalMinutes == nil)
    }

    @Test func wakeTimeMustBeAFiveMinuteStepBetweenFourAndNoon() async throws {
        let original = try await seed()
        for bad in [235, 725, 422] {
            await #expect(throws: SettingsError.invalidWakeTime) { try await service.update { $0.weekdayWakeMinutes = bad } }
            await #expect(throws: SettingsError.invalidWakeTime) { try await service.update { $0.weekendWakeMinutes = bad } }
            #expect(try await profiles.load() == original)
        }
        #expect(await log.calls.isEmpty)

        for good in [240, 720, 425] {
            let result = try await service.update { $0.weekdayWakeMinutes = good; $0.weekendWakeMinutes = good }
            #expect(result.weekdayWakeMinutes == good && result.weekendWakeMinutes == good)
        }
        let cleared = try await service.update { $0.weekdayWakeMinutes = nil; $0.weekendWakeMinutes = nil }
        #expect(cleared.weekdayWakeMinutes == nil && cleared.weekendWakeMinutes == nil)
    }

    @Test func bedtimeLeadMustBeOneOfTheChoices() async throws {
        let original = try await seed()
        await #expect(throws: SettingsError.invalidBedtimeLead) { try await service.update { $0.bedtimeReminderLeadMinutes = 20 } }
        #expect(try await profiles.load() == original)

        for good in [15, 30, 45, 60] {
            let result = try await service.update { $0.bedtimeReminderLeadMinutes = good }
            #expect(result.bedtimeReminderLeadMinutes == good)
        }
        let cleared = try await service.update { $0.bedtimeReminderLeadMinutes = nil }
        #expect(cleared.bedtimeReminderLeadMinutes == nil)
    }

    @Test func storedOutOfRangeGoalDoesNotBlockAnotherSetting() async throws {
        try await seed(UserProfile(sleepGoalMinutes: 2000, createdAt: earlier, updatedAt: earlier))

        let result = try await service.update { $0.theme = .amethyst }
        #expect(result.theme == .amethyst && result.sleepGoalMinutes == 2000)
    }
}
