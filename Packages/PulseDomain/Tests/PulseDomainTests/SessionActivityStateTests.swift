import Foundation
@testable import PulseDomain
import Testing

private let sessionID = UUID(uuidString: "00000000-0000-0000-0000-000000000042") ?? UUID()

private func makeState(title: String = "Push A", restEndsAt: Date? = nil) -> SessionActivityState {
    SessionActivityState(
        sessionID: sessionID,
        title: title,
        startedAt: Date(timeIntervalSince1970: 1_000),
        restStartedAt: restEndsAt.map { $0.addingTimeInterval(-90) },
        restEndsAt: restEndsAt,
        nextSet: "Développé couché · 70 kg × 5",
        nextSetID: UUID(uuidString: "00000000-0000-0000-0000-000000000007")
    )
}

@Suite("SessionActivityState and test doubles")
struct SessionActivityStateTests {
    @Test("the activity state survives a Codable round trip")
    func codableRoundTrip() throws {
        let state = makeState(restEndsAt: Date(timeIntervalSince1970: 2_000))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(SessionActivityState.self, from: data) == state)
    }

    @Test("the state without rest or next set survives a Codable round trip")
    func codableRoundTripWithoutOptionals() throws {
        var state = makeState()
        state.nextSet = nil
        state.nextSetID = nil
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(SessionActivityState.self, from: data) == state)
    }

    @Test("the rest notifier keeps the schedules in order and counts the cancellations")
    func restNotifierRecords() async {
        let notifier = StubRestTimerNotifier()
        let first = Date(timeIntervalSince1970: 100)
        let second = Date(timeIntervalSince1970: 200)
        await notifier.scheduleRestEnd(at: first, message: RestEndMessage(title: "Repos terminé", body: "Série 2"))
        await notifier.scheduleRestEnd(at: second, message: RestEndMessage(title: "Repos terminé", body: "Série 3"))
        await notifier.cancelRestEnd()
        let scheduled = await notifier.scheduled
        #expect(scheduled.map(\.date) == [first, second])
        #expect(scheduled.map(\.message.body) == ["Série 2", "Série 3"])
        #expect(await notifier.cancelCount == 1)
    }

    @Test("the activity controller keeps starts, updates and ends in order")
    func activityControllerRecords() async {
        let controller = StubSessionActivityController()
        let started = makeState()
        let resting = makeState(restEndsAt: Date(timeIntervalSince1970: 2_000))
        await controller.start(started)
        await controller.update(resting)
        await controller.end()
        await controller.endAll(except: sessionID)
        await controller.endAll(except: nil)
        #expect(await controller.states == [started, resting])
        #expect(await controller.endCount == 1)
        #expect(await controller.endAllCalls == [sessionID, nil])
    }
}
