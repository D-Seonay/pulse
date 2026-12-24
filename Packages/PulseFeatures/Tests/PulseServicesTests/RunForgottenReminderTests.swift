import Foundation
import PulseDomain
import Testing

@testable import PulseServices

/// Watching for a forgotten run only makes sense with kept points.
@Suite(.timeLimit(.minutes(1)))
struct RunForgottenReminderTests {
    /// All positions too imprecise (approximate location): no reminder and no forgotten alert, which would offer to end at the
    /// start while the user is running. The first kept point opens the watch, starting from it.
    @Test func noForgottenReminderWithoutAKeptPoint() async throws {
        let fixture = RunSessionFixture()
        _ = try await fixture.service.start(.free())
        #expect(await fixture.reminders.scheduled.isEmpty)
        let blurred = (1...130).map { step in
            RunTraceFactory.point(northMeters: Double(step) * 40, second: step * 15, start: fixture.start, accuracy: 1_500)
        }
        await fixture.push(blurred)
        #expect(await fixture.reminders.scheduled.isEmpty)
        #expect(await fixture.service.forgottenEnd() == nil)

        let fixAt = fixture.clock.now.addingTimeInterval(1)
        let fix = RunTraceFactory.point(northMeters: 0, second: Int(fixAt.timeIntervalSince(fixture.start)), start: fixture.start)
        await fixture.push([fix])
        #expect(await fixture.reminders.scheduled == [fixAt.addingTimeInterval(RunSessionService.forgottenAfter)])
        fixture.advance(minutes: 31)
        #expect(await fixture.service.forgottenEnd() == fixAt)
    }
}
