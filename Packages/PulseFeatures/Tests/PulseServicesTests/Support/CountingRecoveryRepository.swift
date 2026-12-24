import Foundation
import PulseDomain
import PulseServices

/// In-memory recovery repository that counts its calls and its score saves,
/// and can suspend each of these saves behind a gate.
actor CountingRecoveryRepository: RecoveryRepository {
    private let inner: InMemoryRecoveryRepository
    private var recoverySaveGate: Gate?
    /// All calls, reads included.
    private(set) var calls = 0
    private(set) var recoverySaves = 0

    init(calendar: Calendar) {
        inner = InMemoryRecoveryRepository(calendar: calendar)
    }

    func holdRecoverySaves(at gate: Gate) {
        recoverySaveGate = gate
    }

    func dailyRecoveries(from: Date, to: Date) async throws -> [DailyRecovery] {
        calls += 1
        return try await inner.dailyRecoveries(from: from, to: to)
    }

    func save(_ recovery: DailyRecovery) async throws {
        calls += 1
        recoverySaves += 1
        if let gate = recoverySaveGate { await gate.pass() }
        try await inner.save(recovery)
    }

    func checkIns(from: Date, to: Date) async throws -> [CheckIn] {
        calls += 1
        return try await inner.checkIns(from: from, to: to)
    }

    func save(_ checkIn: CheckIn) async throws {
        calls += 1
        try await inner.save(checkIn)
    }

    func backfillSleepStages(_ nights: [NightSample]) async throws {
        calls += 1
        try await inner.backfillSleepStages(nights)
    }
}
