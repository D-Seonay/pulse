import Foundation
@testable import PulseDomain
import Testing

/// The weeks of a block (#247): accumulation, one intensification week, one deload week, then finished.
@Suite struct TrainingBlockTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        return calendar
    }()

    private func date(_ key: String, hour: Int = 10) -> Date {
        let midnight = CivilDay.date(for: key, calendar: calendar) ?? .distantPast
        return calendar.date(byAdding: .hour, value: hour, to: midnight) ?? midnight
    }

    @Test(arguments: [
        (4, [BlockPhase.accumulation, .accumulation, .intensification, .deload]),
        (6, [.accumulation, .accumulation, .accumulation, .accumulation, .intensification, .deload]),
        (8, [.accumulation, .accumulation, .accumulation, .accumulation, .accumulation, .accumulation, .intensification, .deload])
    ])
    func phasesFollowTheWeekNumber(weeks: Int, phases: [BlockPhase]) {
        #expect((1...weeks).map { TrainingBlock.phase(ofWeek: $0, weeks: weeks) } == phases)
    }

    @Test func weeksAreClampedFromFourToEight() {
        #expect(TrainingBlock(weeks: 2, startDayKey: "2026-12-14").weeks == 4)
        #expect(TrainingBlock(weeks: 12, startDayKey: "2026-12-14").weeks == 8)
        #expect(TrainingBlock(weeks: 6, startDayKey: "2026-12-14").weeks == 6)
    }

    @Test func positionWalksThroughTheBlockThenStops() throws {
        let block = TrainingBlock(weeks: 6, startDayKey: "2026-12-14")
        #expect(block.position(on: date("2026-12-13"), calendar: calendar) == .upcoming(start: date("2026-12-14", hour: 0)))
        let third = try #require(block.position(on: date("2026-12-30"), calendar: calendar))
        guard case .running(let week) = third else {
            Issue.record("La semaine 3 devrait courir")
            return
        }
        #expect(week.number == 3 && week.total == 6 && week.phase == .accumulation)
        #expect(week.start == date("2026-12-28", hour: 0) && week.end == date("2027-01-04", hour: 0))
        // On the Sunday evening of the last week, the deload is still running; the following Monday, the block is finished.
        if case .running(let last)? = block.position(on: date("2027-01-24", hour: 23), calendar: calendar) {
            #expect(last.number == 6 && last.phase == .deload)
        } else {
            Issue.record("La semaine 6 devrait courir")
        }
        #expect(block.position(on: date("2027-01-25"), calendar: calendar) == .finished(end: date("2027-01-25", hour: 0)))
        #expect(block.position(on: date("2027-03-01"), calendar: calendar) == .finished(end: date("2027-01-25", hour: 0)))
    }

    @Test func weeksSurviveTheDaylightSavingChange() {
        // The switch to daylight saving time (March 29, 2026) does not shift the Mondays.
        let block = TrainingBlock(weeks: 4, startDayKey: "2026-03-23")
        #expect(block.week(2, calendar: calendar)?.start == date("2026-03-30", hour: 0))
        #expect(block.end(calendar: calendar) == date("2026-04-20", hour: 0))
    }

    @Test func unreadableKeyHasNoPosition() {
        #expect(TrainingBlock(weeks: 4, startDayKey: "lundi").position(on: date("2026-12-14"), calendar: calendar) == nil)
    }

    @Test func mondaysAreFoundFromAnyDay() {
        #expect(TrainingBlock.monday(of: date("2026-12-10"), calendar: calendar) == date("2026-12-07", hour: 0))
        #expect(TrainingBlock.monday(of: date("2026-12-13"), calendar: calendar) == date("2026-12-07", hour: 0))
        #expect(TrainingBlock.nextMonday(after: date("2026-12-07"), calendar: calendar) == date("2026-12-14", hour: 0))
        #expect(TrainingBlock.nextMonday(after: date("2026-12-13"), calendar: calendar) == date("2026-12-14", hour: 0))
        #expect(TrainingBlock.monday(onOrAfter: date("2026-12-14"), calendar: calendar) == date("2026-12-14", hour: 0))
        #expect(TrainingBlock.monday(onOrAfter: date("2026-12-15"), calendar: calendar) == date("2026-12-21", hour: 0))
    }

    @Test func relaunchKeepsTheDurationFromTheNextMonday() {
        let block = TrainingBlock(weeks: 5, startDayKey: "2026-11-02")
        #expect(block.relaunched(on: date("2026-12-07"), calendar: calendar) == TrainingBlock(weeks: 5, startDayKey: "2026-12-07"))
        #expect(block.relaunched(on: date("2026-12-09"), calendar: calendar) == TrainingBlock(weeks: 5, startDayKey: "2026-12-14"))
    }

    @Test func blockStartsOnTheMondayOfTheChosenWeek() {
        let block = TrainingBlock(weeks: 6, startingWeekOf: date("2026-12-17"), calendar: calendar)
        #expect(block.startDayKey == "2026-12-14")
    }

    @Test func programWithoutBlockDecodesFromOlderJSON() throws {
        let program = Program(name: "Force", sessionsPerWeek: 3, weekLayout: Array(repeating: nil, count: 7), days: [],
                              createdAt: .distantPast, updatedAt: .distantPast)
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(program)) as? [String: Any])
        #expect(object["block"] == nil)
        object.removeValue(forKey: "block")
        let decoded = try JSONDecoder().decode(Program.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.block == nil)
        var blocked = program
        blocked.block = TrainingBlock(weeks: 6, startDayKey: "2026-12-14")
        #expect(try JSONDecoder().decode(Program.self, from: JSONEncoder().encode(blocked)).block == blocked.block)
    }
}
