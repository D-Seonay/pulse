import Foundation
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// The Apple Health access request made after onboarding (Settings, check-in banner).
struct HealthAccessTests {
    private struct Refused: Error {}

    /// A source that counts the access requests, and can make them fail.
    private final class CountingSource: HealthSampleSource {
        private let count = Mutex(0)
        private let fails: Bool

        init(fails: Bool = false) {
            self.fails = fails
        }

        var requests: Int { count.withLock { $0 } }

        func requestAuthorization() async throws {
            count.withLock { $0 += 1 }
            if fails { throw Refused() }
        }

        func profileHints() async throws -> HealthProfileHints { HealthProfileHints() }

        func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
            throw Refused()
        }
    }

    /// Counts the follow-ups to a request (restarting the Apple Health observers, in the app).
    private final class FollowUps: Sendable {
        private let count = Mutex(0)

        var value: Int { count.withLock { $0 } }

        func add() {
            count.withLock { $0 += 1 }
        }
    }

    private let cache = InMemoryHealthSampleCache()
    private let once = InMemoryOnceLog()
    private let followUps = FollowUps()

    private func access(_ source: CountingSource) -> HealthAccess {
        HealthAccess(source: source, cache: cache, once: once, afterRequest: { [followUps] in followUps.add() })
    }

    @Test func nothingWasRequestedOnAFreshInstall() async {
        #expect(await access(CountingSource()).wasRequested() == false)
        #expect(!once.hasHappened(.healthAccessRequest))
    }

    @Test func aRequestIsRememberedAndFollowedUp() async throws {
        let source = CountingSource()
        let access = access(source)
        try await access.request()
        #expect(source.requests == 1)
        #expect(once.hasHappened(.healthAccessRequest))
        #expect(followUps.value == 1)
        #expect(await access.wasRequested())
    }

    @Test func aFailedRequestIsNotRemembered() async {
        let source = CountingSource(fails: true)
        let access = access(source)
        await #expect(throws: Refused.self) { try await access.request() }
        #expect(source.requests == 1)
        #expect(!once.hasHappened(.healthAccessRequest))
        #expect(followUps.value == 0)
        #expect(await access.wasRequested() == false)
    }

    /// An install from before this setting: the request was made at onboarding without being remembered. Data already read proves
    /// it, and the request is remembered from then on.
    @Test func cachedHealthDataProvesAnEarlierRequest() async throws {
        let night = Date(timeIntervalSince1970: 1_800_000_000)
        try await cache.insert([CachedHealthSample(kind: .restingHeartRate, start: night, end: night, value: 52, fetchedAt: night)])
        #expect(await access(CountingSource()).wasRequested())
        #expect(once.hasHappened(.healthAccessRequest))
    }

    /// A cached run or weigh-in proves nothing: Pulse rereads the ones it wrote itself in Apple Health, without ever having asked
    /// to read the nights.
    @Test func aCachedWorkoutOrWeighInProvesNothing() async throws {
        let morning = Date(timeIntervalSince1970: 1_800_000_000)
        try await cache.insert([
            CachedHealthSample(kind: .run, start: morning, end: morning.addingTimeInterval(1_800), fetchedAt: morning),
            CachedHealthSample(kind: .bodyMass, start: morning, end: morning, value: 74, fetchedAt: morning)
        ])
        #expect(await access(CountingSource()).wasRequested() == false)
        #expect(!once.hasHappened(.healthAccessRequest))
    }
}
