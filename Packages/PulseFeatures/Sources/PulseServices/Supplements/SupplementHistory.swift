import Foundation
import PulseDomain

/// L'historique d'un complément sur 30 jours, pour sa fiche : chaque jour (dû ou non, pris ou non) et ses prises.
public struct SupplementHistory: Sendable, Equatable {
    /// Un jour de la fenêtre.
    public struct Day: Sendable, Equatable, Identifiable {
        /// Minuit local du jour.
        public var date: Date
        /// Le complément était prévu ce jour-là (déjà créé, et ce jour de la semaine).
        public var isDue: Bool
        /// La dernière prise du jour, prévue ou non.
        public var intake: SupplementIntake?

        public init(date: Date, isDue: Bool, intake: SupplementIntake?) {
            self.date = date
            self.isDue = isDue
            self.intake = intake
        }

        public var id: Date { date }
        public var isTaken: Bool { intake != nil }
    }

    /// Les 30 derniers jours, du plus ancien à aujourd'hui.
    public var days: [Day]
    /// Les prises des 30 derniers jours, la plus récente d'abord.
    public var intakes: [SupplementIntake]

    public init(days: [Day], intakes: [SupplementIntake]) {
        self.days = days
        self.intakes = intakes
    }

    public static let empty = SupplementHistory(days: [], intakes: [])

    /// L'historique de `supplement` dans `schedule`, jusqu'à `today` compris.
    public static func compute(for supplement: Supplement, schedule: SupplementSchedule, today: Date) -> SupplementHistory {
        let calendar = schedule.calendar
        let todayStart = calendar.startOfDay(for: today)
        let days = (0..<SupplementRegularity.windowDays).reversed().compactMap { offset -> Day? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { return nil }
            return Day(date: day, isDue: schedule.isDue(supplement, on: day),
                       intake: schedule.latestIntake(of: supplement.id, on: day))
        }
        let start = days.first?.date ?? todayStart
        let intakes = schedule.intakes
            .filter { $0.supplementID == supplement.id && $0.takenAt >= start }
            .sorted { $0.takenAt > $1.takenAt }
        return SupplementHistory(days: days, intakes: intakes)
    }
}

extension SupplementService {
    /// L'historique d'un complément non archivé sur 30 jours ; vide s'il n'existe plus ou est archivé.
    public func history(supplementID: UUID) async throws -> SupplementHistory {
        let schedule = try await loadSchedule(weightKg: nil)
        guard let supplement = schedule.supplements.first(where: { $0.id == supplementID }) else { return .empty }
        return SupplementHistory.compute(for: supplement, schedule: schedule, today: now())
    }
}
