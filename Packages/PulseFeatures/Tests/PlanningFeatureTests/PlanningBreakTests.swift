import Foundation
import PlanningFeature
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

@MainActor
struct PlanningBreakTests {
    @Test func aNewBreakRunsFromTodayUntilSundayAndPausesTheWeek() async throws {
        let fixture = PlanningFixture()
        try await fixture.activate()
        let model = PlanningModel(environment: fixture.environment)
        await model.load()
        #expect(model.currentBreak == nil && !model.isPausedToday)

        model.newBreak()
        var draft = try #require(model.breakDraft)
        #expect(draft.reason == .vacation && draft.editing == nil)
        #expect(model.days.last.map { PlanningClock.calendar.isDate($0.date, inSameDayAs: draft.lastDay) } == true)
        draft.reason = .illness
        model.breakDraft = draft
        await model.saveBreak()

        #expect(model.breakDraft == nil && model.errorMessage == nil)
        #expect(model.isPausedToday && model.currentBreak?.reason == .illness)
        #expect(model.days[1].state == .missed, "Tuesday stays missed: the break starts today")
        let wednesday = model.days[2]
        #expect(wednesday.state == .paused)
        #expect(model.detail(of: wednesday) == "Pause · Malade")
        #expect(model.spokenDetail(of: wednesday) == "Pause, Malade")
        #expect(model.icon(of: wednesday) == "bed.double")

        await model.endBreak()
        #expect(model.currentBreak == nil, "A break that started today is removed")
        #expect(model.days[2].state == .planned)
    }

    @Test func aBreakThatEndedBeforeTodayIsRefused() async throws {
        let fixture = PlanningFixture()
        try await fixture.activate()
        let model = PlanningModel(environment: fixture.environment)
        await model.load()
        model.newBreak()
        var draft = try #require(model.breakDraft)
        draft.firstDay = model.days[0].date
        draft.lastDay = model.days[1].date
        model.breakDraft = draft
        await model.saveBreak()
        #expect(model.errorMessage == "Une pause doit aller au moins jusqu'à aujourd'hui.")
        #expect(model.breakDraft != nil && model.currentBreak == nil)
    }

    @Test func quickLengthsEndOnSundayOrAfterOneOrTwoWeeks() async throws {
        let fixture = PlanningFixture()
        let model = PlanningModel(environment: fixture.environment)
        let calendar = PlanningClock.calendar
        let wednesday = fixture.now
        func day(_ length: TrainingBreakLength) -> Int {
            calendar.component(.day, from: model.lastDay(of: length, from: wednesday))
        }
        let days: [Int] = [day(.thisWeek), day(.oneWeek), day(.twoWeeks)]
        #expect(days == [22, 24, 1])
    }
}
