import Foundation
import PulseDomain
import Testing

private let t0 = Date(timeIntervalSince1970: 1_794_700_000)

@Test func aSuccessClearsTheError() {
    var status = CloudSyncStatus()
    status.record(CloudSyncEvent(endDate: t0, problem: .network))
    #expect(status.lastError == .network && status.failingSince == t0 && status.lastSuccess == nil)
    status.record(CloudSyncEvent(endDate: t0.addingTimeInterval(60), problem: nil))
    #expect(status.lastSuccess == t0.addingTimeInterval(60))
    #expect(status.lastError == nil && status.lastErrorAt == nil && status.failingSince == nil)
}

/// A run of failures keeps the date of the first: the error becomes durable after 24 h without success.
@Test func anErrorBecomesDurableAfterADayWithoutSuccess() {
    var status = CloudSyncStatus(lastSuccess: t0.addingTimeInterval(-3_600))
    status.record(CloudSyncEvent(endDate: t0, problem: .quotaExceeded))
    status.record(CloudSyncEvent(endDate: t0.addingTimeInterval(3_600), problem: .partialFailure))
    #expect(status.failingSince == t0 && status.lastError == .partialFailure)
    #expect(!status.isDurableError(at: t0.addingTimeInterval(23 * 3_600)))
    #expect(status.isDurableError(at: t0.addingTimeInterval(24 * 3_600)))
    #expect(!CloudSyncStatus(lastSuccess: t0).isDurableError(at: t0.addingTimeInterval(100 * 3_600)))
}

/// An event older than the last known one (notifications received out of order) does not rewind the state.
@Test func anOlderEventDoesNotRewindTheStatus() {
    var status = CloudSyncStatus()
    status.record(CloudSyncEvent(endDate: t0, problem: nil))
    status.record(CloudSyncEvent(endDate: t0.addingTimeInterval(-60), problem: .network))
    #expect(status.lastSuccess == t0 && status.lastError == nil)
}

@Test func theStatusRoundTripsThroughJSON() throws {
    var status = CloudSyncStatus(lastSuccess: t0)
    status.record(CloudSyncEvent(endDate: t0.addingTimeInterval(10), problem: .noAccount))
    let decoded = try JSONDecoder().decode(CloudSyncStatus.self, from: JSONEncoder().encode(status))
    #expect(decoded == status)
}
