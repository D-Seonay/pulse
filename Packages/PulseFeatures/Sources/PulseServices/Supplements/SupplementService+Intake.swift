import Foundation
import PulseDomain

/// Taking and unchecking a supplement, with the stock and Apple Health (spec M5 §5, §6). Each method fits in one operation
/// of the service's queue.
extension SupplementService {
    func recordIntake(supplementID: UUID, day: Date?, weightKg: Double?) async throws -> Bool {
        let now = now()
        let dayStart = calendar.startOfDay(for: day ?? now)
        guard let supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == supplementID }),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        let existing = try await supplements.intakes(from: dayStart, to: dayEnd)
        guard !existing.contains(where: { $0.supplementID == supplementID }) else { return false }
        let takenAt = now >= dayStart && now < dayEnd ? now : min(now, dayEnd.addingTimeInterval(-60))
        return try await save(intakeOf: supplement, takenAt: takenAt, weightKg: weightKg, now: now)
    }

    /// An intake noted afterwards at `takenAt`, within the 30 days of the detail screen and never in the future.
    func recordPastIntake(supplementID: UUID, at takenAt: Date, weightKg: Double?) async throws -> Bool {
        let now = now()
        let dayStart = calendar.startOfDay(for: takenAt)
        guard takenAt <= now,
              let oldest = calendar.date(byAdding: .day, value: 1 - SupplementRegularity.windowDays,
                                         to: calendar.startOfDay(for: now)),
              dayStart >= oldest,
              let supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == supplementID }),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        let existing = try await supplements.intakes(from: dayStart, to: dayEnd)
        guard !existing.contains(where: { $0.supplementID == supplementID }) else { return false }
        return try await save(intakeOf: supplement, takenAt: takenAt, weightKg: weightKg, now: now)
    }

    /// Saves the intake, removes a dose from the stock and writes it to Apple Health.
    private func save(intakeOf supplement: Supplement, takenAt: Date, weightKg: Double?, now: Date) async throws -> Bool {
        var supplement = supplement
        let supplementID = supplement.id
        // The dose of the day of the intake: a weight that changes later does not rewrite the history.
        let dose = supplement.dose(weightKg: weightKg)
        let intake = SupplementIntake(supplementID: supplementID, takenAt: takenAt, dose: dose, createdAt: now, updatedAt: now)
        try await supplements.save(intake)
        if let stock = supplement.stockDoses {
            let remaining = max(0, stock - 1)
            // What the intake really removes: nothing from a stock at zero. Unchecking will only restore that.
            if stock - remaining != 1 { stockTaken.withLock { $0[intake.id] = stock - remaining } }
            supplement.stockDoses = remaining
            supplement.updatedAt = now
            try await supplements.save(supplement)
        }
        if let written = await writeToHealth(intake, of: supplement) { await markWritten(written) }
        return true
    }

    func removeIntake(supplementID: UUID, day: Date?) async throws -> Bool {
        let now = now()
        let dayStart = calendar.startOfDay(for: day ?? now)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart),
              let intake = try await supplements.intakes(from: dayStart, to: dayEnd)
                .filter({ $0.supplementID == supplementID }).max(by: { $0.takenAt < $1.takenAt }) else { return false }
        try await remove(intake, now: now)
        return true
    }

    /// Removes one intake of the last 30 days (with a margin of a day for a clock moved back); false if it is not there.
    func removeIntake(id: UUID) async throws -> Bool {
        let now = now()
        guard let start = calendar.date(byAdding: .day, value: -SupplementRegularity.windowDays, to: calendar.startOfDay(for: now)),
              let intake = try await supplements.intakes(from: start, to: now.addingTimeInterval(86_400))
                .first(where: { $0.id == id }) else { return false }
        try await remove(intake, now: now)
        return true
    }

    /// Deletes the intake, gives the stock back what it had removed and deletes its Apple Health sample.
    private func remove(_ intake: SupplementIntake, now: Date) async throws {
        let supplementID = intake.supplementID
        try await supplements.delete(intakeID: intake.id)
        if var supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == supplementID }),
           let stock = supplement.stockDoses {
            let restored = stockTaken.withLock { $0[intake.id] } ?? 1
            if restored > 0 {
                supplement.stockDoses = stock + restored
                supplement.updatedAt = now
                try await supplements.save(supplement)
            }
        }
        stockTaken.withLock { $0[intake.id] = nil }
        if let health, let sample = intake.healthKitUUID.flatMap(UUID.init(uuidString:)) {
            // The sample may have been deleted in the Health app: the intake is unchecked no matter what.
            do {
                try await health.deleteSupplementSample(id: sample)
            } catch {
                logger.failure("Supplement intake not removed from Apple Health", error)
            }
        }
    }

    // MARK: - Apple Health

    public func healthAccess() async -> HealthWriteAccess {
        await health?.supplementWriteAccess() ?? .unavailable
    }

    /// Shows the system request if it was never made.
    public func requestHealthAccess() async -> HealthWriteAccess {
        await health?.requestSupplementWriteAccess() ?? .unavailable
    }

    /// Rewrites the intakes of the last 7 days that Apple Health did not receive (iPhone locked at intake).
    public func retryHealthWrites() async {
        guard let health, await health.supplementWriteAccess() == .authorized else { return }
        try? await queue.run {
            let now = self.now()
            guard let start = self.calendar.date(byAdding: .day, value: -Self.healthRetryDays, to: now) else { return }
            let pending = try await self.supplements.intakes(from: start, to: now.addingTimeInterval(1)).filter { !$0.writtenToHealthKit }
            guard !pending.isEmpty else { return }
            let byID = Dictionary(try await self.supplements.supplements(includeArchived: true).map { ($0.id, $0) },
                                  uniquingKeysWith: { first, _ in first })
            for intake in pending {
                guard let supplement = byID[intake.supplementID],
                      let written = await self.writeToHealth(intake, of: supplement) else { continue }
                await self.markWritten(written)
            }
        }
    }

    /// The intake marked as written, or `nil` when nothing needs writing (no type, unit not convertible, no access) or when
    /// the write fails.
    private func writeToHealth(_ intake: SupplementIntake, of supplement: Supplement) async -> SupplementIntake? {
        guard let health, let type = supplement.healthType,
              let amount = SupplementHealthDose.amount(dose: intake.dose, unit: supplement.unit, type: type),
              await health.supplementWriteAccess() == .authorized else { return nil }
        let id: UUID
        do {
            id = try await health.save(SupplementHealthEntry(intakeID: intake.id, type: type, amount: amount, date: intake.takenAt))
        } catch {
            logger.failure("Supplement intake not written to Apple Health", error)
            return nil
        }
        var written = intake
        written.writtenToHealthKit = true
        written.healthKitUUID = id.uuidString
        written.updatedAt = now()
        return written
    }

    /// Records that the intake is written to Apple Health. If saving that record fails, the sample just written is removed
    /// (#216): the intake stays « à écrire », and the 7-day retry writes only one, not a second. The intake itself is already
    /// saved: the failure is noted, it does not make the intake fail.
    private func markWritten(_ written: SupplementIntake) async {
        do {
            try await supplements.save(written)
        } catch {
            logger.failure("Intake written to Apple Health but not marked: sample removed", error)
            guard let health, let sample = written.healthKitUUID.flatMap(UUID.init(uuidString:)) else { return }
            do {
                try await health.deleteSupplementSample(id: sample)
            } catch {
                logger.failure("Supplement sample not removed from Apple Health", error)
            }
        }
    }

}
