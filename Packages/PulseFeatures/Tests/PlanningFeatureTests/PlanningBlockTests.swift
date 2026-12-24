import Foundation
import PlanningFeature
import PulseDomain
import PulseServices
import Testing

/// The active program block in Planning (#247), on Wednesday, November 18, 2026.
@MainActor
struct PlanningBlockTests {
    private func model(block: TrainingBlock?, accepted: Date? = nil) async throws -> PlanningModel {
        let fixture = PlanningFixture()
        var program = fixture.program
        program.block = block
        try await fixture.programs.save(program)
        try await fixture.profiles.save(UserProfile(onboardingCompletedAt: PlanningClock.date(day: 1), activeProgramID: program.id,
                                                    deloadWeekStartedAt: accepted))
        let model = PlanningModel(environment: fixture.environment)
        await model.load()
        return model
    }

    @Test func theWeekOfTheBlockAndItsComingDeload() async throws {
        // A 6-week block from November 2: week 3, deload the week of December 7.
        let block = try #require(try await model(block: TrainingBlock(weeks: 6, startDayKey: "2026-11-02")).block)
        #expect(block.title == "Semaine 3 / 6 · Accumulation" && block.titleSpoken == "Semaine 3 sur 6, accumulation")
        #expect(block.detail == "Décharge prévue la semaine du 7 décembre." && block.current == 3 && block.weeks == 6)
    }

    @Test func theDeloadIsAnnouncedNextWeekThenThisWeek() async throws {
        let next = try #require(try await model(block: TrainingBlock(weeks: 4, startDayKey: "2026-11-02")).block)
        #expect(next.title == "Semaine 3 / 4 · Intensification" && next.detail == "Décharge prévue la semaine prochaine.")
        let now = try #require(try await model(block: TrainingBlock(weeks: 4, startDayKey: "2026-10-26")).block)
        #expect(now.title == "Semaine 4 / 4 · Décharge")
        #expect(now.detail == "Décharge prévue cette semaine : volume −40 %, charges −10 %.")
    }

    @Test func anEarlyDeloadReplacesThePlannedOne() async throws {
        // Early deload accepted on November 16, the planned deload week starts on the 23rd: less than 10 days.
        let block = try #require(try await model(block: TrainingBlock(weeks: 4, startDayKey: "2026-11-02"),
                                                 accepted: PlanningClock.date(day: 16, hour: 8)).block)
        #expect(block.detail == "Décharge prévue remplacée par ta décharge anticipée : la dernière semaine reste normale.")
    }

    @Test func upcomingAndFinishedBlocks() async throws {
        let upcoming = try #require(try await model(block: TrainingBlock(weeks: 5, startDayKey: "2026-11-23")).block)
        #expect(upcoming.title == "Bloc de 5 semaines à partir du 23 novembre" && upcoming.current == 0)
        #expect(upcoming.detail == "Décharge prévue la semaine du 21 décembre.")
        let finished = try #require(try await model(block: TrainingBlock(weeks: 4, startDayKey: "2026-10-12")).block)
        #expect(finished.title == "Bloc de 4 semaines terminé" && finished.current == 5)
        #expect(try await model(block: nil).block == nil)
    }
}
