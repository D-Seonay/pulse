import Foundation
@testable import LiveSessionFeature
import PulseServices
import Testing

/// The cadence of the « Reprendre la séance » banner (#291): every second during a rest, every minute once the rest is
/// over, even while the session keeps that finished rest.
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

    /// The rest is over but the session keeps it until the next set: no more redraw every second.
    @Test func aFinishedRestFallsBackToTheMinute() {
        let rest = LiveRest(startedAt: start.addingTimeInterval(600), endsAt: start.addingTimeInterval(690), exerciseID: UUID())
        let session = LiveSession(title: "Push", startedAt: start, lastActionAt: start, rest: rest)
        let from = start.addingTimeInterval(700)
        #expect(ticks(session, from: from, count: 3) == [from, start.addingTimeInterval(720), start.addingTimeInterval(780)])
    }
}
