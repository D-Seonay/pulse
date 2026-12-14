import Foundation
import PulseDomain

/// La prise et la décoche d'un complément, avec le stock et Apple Santé (spec M5 §5, §6). Chaque méthode tient dans une
/// opération de la file du service.
extension SupplementService {
    func recordIntake(supplementID: UUID, day: Date?, weightKg: Double?) async throws -> Bool {
        let now = now()
        let dayStart = calendar.startOfDay(for: day ?? now)
        guard var supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == supplementID }),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        let existing = try await supplements.intakes(from: dayStart, to: dayEnd)
        guard !existing.contains(where: { $0.supplementID == supplementID }) else { return false }
        let takenAt = now >= dayStart && now < dayEnd ? now : min(now, dayEnd.addingTimeInterval(-60))
        // La dose du jour de la prise : un poids qui change ensuite ne réécrit pas l'historique.
        let dose = supplement.dose(weightKg: weightKg)
        let intake = SupplementIntake(supplementID: supplementID, takenAt: takenAt, dose: dose, createdAt: now, updatedAt: now)
        try await supplements.save(intake)
        if let stock = supplement.stockDoses {
            let remaining = max(0, stock - 1)
            // Ce que la prise retire vraiment : rien d'un stock à zéro. La décoche ne remontera que cela.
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
            // L'échantillon a pu être supprimé dans l'app Santé : la prise est décochée quoi qu'il arrive.
            do {
                try await health.deleteSupplementSample(id: sample)
            } catch {
                logger.failure("Prise de complément non retirée d'Apple Santé", error)
            }
        }
        return true
    }

    // MARK: - Apple Santé

    public func healthAccess() async -> HealthWriteAccess {
        await health?.supplementWriteAccess() ?? .unavailable
    }

    /// Montre la demande système si elle n'a jamais été faite.
    public func requestHealthAccess() async -> HealthWriteAccess {
        await health?.requestSupplementWriteAccess() ?? .unavailable
    }

    /// Réécrit les prises des 7 derniers jours qu'Apple Santé n'a pas reçues (iPhone verrouillé à la prise).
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

    /// La prise marquée écrite, ou `nil` quand rien n'est à écrire (pas de type, unité non convertible, pas d'accès) ou que
    /// l'écriture échoue.
    private func writeToHealth(_ intake: SupplementIntake, of supplement: Supplement) async -> SupplementIntake? {
        guard let health, let type = supplement.healthType,
              let amount = SupplementHealthDose.amount(dose: intake.dose, unit: supplement.unit, type: type),
              await health.supplementWriteAccess() == .authorized else { return nil }
        let id: UUID
        do {
            id = try await health.save(SupplementHealthEntry(intakeID: intake.id, type: type, amount: amount, date: intake.takenAt))
        } catch {
            logger.failure("Prise de complément non écrite dans Apple Santé", error)
            return nil
        }
        var written = intake
        written.writtenToHealthKit = true
        written.healthKitUUID = id.uuidString
        written.updatedAt = now()
        return written
    }

    /// Retient que la prise est écrite dans Apple Santé. Si cet enregistrement échoue, l'échantillon tout juste écrit est
    /// retiré (#216) : la prise reste « à écrire », et le nouvel essai des 7 jours n'en écrit qu'un, pas un second. La prise
    /// elle-même est déjà enregistrée : l'échec est noté, il ne fait pas échouer la prise.
    private func markWritten(_ written: SupplementIntake) async {
        do {
            try await supplements.save(written)
        } catch {
            logger.failure("Prise écrite dans Apple Santé mais non marquée : échantillon retiré", error)
            guard let health, let sample = written.healthKitUUID.flatMap(UUID.init(uuidString:)) else { return }
            do {
                try await health.deleteSupplementSample(id: sample)
            } catch {
                logger.failure("Échantillon de complément non retiré d'Apple Santé", error)
            }
        }
    }

}
