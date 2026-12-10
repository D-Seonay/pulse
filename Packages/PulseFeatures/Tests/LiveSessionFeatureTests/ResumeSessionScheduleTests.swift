import Foundation
@testable import LiveSessionFeature
import PulseServices
import Testing

/// La cadence du bandeau « Reprendre la séance » (#291) : à la seconde pendant un repos, à la minute une fois le repos fini,
/// même tant que la séance garde ce repos terminé.
@Suite struct ResumeSessionScheduleTests {
    private let start = LiveClock.date("2026-11-02T08:00")

    private func ticks(_ session: LiveSession, from date: Date, count: Int) -> [Date] {
        Array(ResumeSessionSchedule(session: session).entries(from: date, mode: .normal).prefix(count))
    }

    @Test func outsideARestTheBannerTicksEveryMinute() {
        let session = LiveSession(title: "Push", startedAt: start, lastActionAt: start)
        let from = start.addingTimeInterval(90)
        #expect(ticks(session, from: from, count: 3) == [from, start.addingTimeInterval(120), start.addingTimeInterval(180)])
    }

    @Test func duringARestItTicksEverySecondUntilTheEnd() {
        let rest = LiveRest(startedAt: start.addingTimeInterval(600), endsAt: start.addingTimeInterval(603), exerciseID: UUID())
        let session = LiveSession(title: "Push", startedAt: start, lastActionAt: start, rest: rest)
        let from = start.addingTimeInterval(600.5)
        #expect(ticks(session, from: from, count: 6) == [
            from, start.addingTimeInterval(601), start.addingTimeInterval(602), start.addingTimeInterval(603),
            start.addingTimeInterval(660), start.addingTimeInterval(720)
        ])
    }

    /// Le repos est fini mais la séance le garde jusqu'à la série suivante : plus de redessin chaque seconde.
    @Test func aFinishedRestFallsBackToTheMinute() {
        let rest = LiveRest(startedAt: start.addingTimeInterval(600), endsAt: start.addingTimeInterval(690), exerciseID: UUID())
        let session = LiveSession(title: "Push", startedAt: start, lastActionAt: start, rest: rest)
        let from = start.addingTimeInterval(700)
        #expect(ticks(session, from: from, count: 3) == [from, start.addingTimeInterval(720), start.addingTimeInterval(780)])
    }
}
