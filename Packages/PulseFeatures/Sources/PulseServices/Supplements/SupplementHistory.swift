import Foundation
import PulseDomain

/// The history of a supplement over 30 days, for its detail screen: each day (due or not, taken or not) and its intakes.
public struct SupplementHistory: Sendable, Equatable {
    /// A day of the window.
    public struct Day: Sendable, Equatable, Identifiable {
        /// Local midnight of the day.
        public var date: Date
        /// The supplement was planned that day (already created, and on that day of the week).
        public var isDue: Bool
        /// The last intake of the day, planned or not.
        public var intake: SupplementIntake?

        public init(date: Date, isDue: Bool, intake: SupplementIntake?) {
            self.date = date
            self.isDue = isDue
            self.intake = intake
        }

        public var id: Date { date }
        public var isTaken: Bool { intake != nil }
    }

    /// The last 30 days, from the oldest to today.
    public var days: [Day]
    /// The intakes of the last 30 days, the most recent first.
    public var intakes: [SupplementIntake]

    public init(days: [Day], intakes: [SupplementIntake]) {
        self.days = days
        self.intakes = intakes
    }

    public static let empty = SupplementHistory(days: [], intakes: [])

    /// The history of `supplement` in `schedule`, up to and including `today`.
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
    /// The history of a non-archived supplement over 30 days; empty if it no longer exists or is archived.
    public func history(supplementID: UUID) async throws -> SupplementHistory {
        let schedule = try await loadSchedule(weightKg: nil)
        guard let supplement = schedule.supplements.first(where: { $0.id == supplementID }) else { return .empty }
        return SupplementHistory.compute(for: supplement, schedule: schedule, today: now())
    }
}
