import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Decides the recovery score of the day from freshly read nights (spec M3 §9.2):
/// nothing before 04:00, computed and recomputed until noon, frozen at noon, check-in when the data is not enough.
/// The first pass after noon recomputes one last time, then freezes: the frozen score is the one from the data at that time.
/// Each saved score carries the adjustments of the planned session and keeps the choice « Séance d'origine ».
/// A single instance is shared by the app: its operations go one after the other through the same queue,
/// so that none reads the score of the day while another writes it.
public final class DailyScoreService: Sendable {
    public static let dayStartHour = 4
    public static let freezeHour = 12

    private let recovery: any RecoveryRepository
    private let calendar: Calendar
    private let queue = SerialTaskQueue()

    public init(recovery: any RecoveryRepository, calendar: Calendar) {
        self.recovery = recovery
        self.calendar = calendar
    }

    /// `plannedDay` at `nil` means « programme illisible »: the score is computed, the adjustments already saved are kept.
    /// `sleepGoalMinutes` is the profile's sleep goal; at `nil`, « profil illisible »: the score already saved for the day
    /// is kept as is, and without a saved score the computation takes the default goal. `cycle`: the cycle phase of the day and
    /// the previous luteal phases when « Tenir compte de mon cycle » is on (#243); `nil` otherwise.
    /// `holdsFreeze`: the cycle setting is on but could not be read (iPhone locked in the background). The score is computed
    /// without it and saved, but not frozen after noon: the next pass that reads the cycle freezes it (#291).
    public func update(nights: [NightSample], plannedDay: PlannedDay?, sleepGoalMinutes: Int?, cycle: CycleContext? = nil,
                       holdsFreeze: Bool = false, now: Date) async throws -> TodayScore {
        try await queue.run {
            try await self.score(nights: nights, plannedDay: plannedDay, sleepGoalMinutes: sleepGoalMinutes, cycle: cycle,
                                 holdsFreeze: holdsFreeze, now: now)
        }
    }

    /// Saves the check-in. Without a measured score, it produces an estimated score, replaced by a measured score before noon;
    /// with a measured score, it is added as a light modifier (`FeelingAdjustment`), until noon. Refused once the day is
    /// frozen, and for a measured score from noon, even if no pass has frozen it yet: nothing is then saved.
    public func saveCheckIn(_ answers: CheckInAnswers, plannedDay: PlannedDay?, now: Date) async throws -> DailyRecovery {
        try await queue.run { try await self.estimate(answers, plannedDay: plannedDay, now: now) }
    }

    /// Saves the user's choice: `true` keeps the original session, `false` goes back to the adjusted session.
    /// Allowed after the freeze: neither the score nor `frozenAt` change.
    public func chooseOriginalSession(_ chosen: Bool, now: Date) async throws -> DailyRecovery {
        try await queue.run {
            guard var existing = try await self.stored(on: self.calendar.startOfDay(for: now)) else {
                throw DailyScoreError.noScoreToday
            }
            existing.originalSessionChosen = chosen
            existing.updatedAt = now
            try await self.recovery.save(existing)
            return existing
        }
    }

    // MARK: - Internal

    // swiftlint:disable:next function_parameter_count
    private func score(nights: [NightSample], plannedDay: PlannedDay?, sleepGoalMinutes: Int?, cycle: CycleContext?,
                       holdsFreeze: Bool, now: Date) async throws -> TodayScore {
        let day = calendar.startOfDay(for: now)
        let hour = calendar.component(.hour, from: now)
        let isAfterFreeze = hour >= Self.freezeHour && !holdsFreeze
        guard hour >= Self.dayStartHour else {
            return .beforeDayStart(yesterday: try await yesterday(before: day))
        }
        let existing = try await stored(on: day)
        if let existing, existing.frozenAt != nil {
            return .scored(existing)
        }

        let tonight = nights.first { calendar.isDate($0.day, inSameDayAs: day) }
            ?? NightSample(day: day, sdnnMs: nil, restingHeartRate: nil, sleep: nil)
        let history = nights.filter { !calendar.isDate($0.day, inSameDayAs: day) }
        let outcome = RecoveryCalculator(calendar: calendar).compute(
            day: day, today: tonight, history: history, sleepGoalMinutes: sleepGoalMinutes ?? SleepGoal.defaultMinutes,
            checkIn: try await checkIn(on: day)?.answers, cycle: cycle)

        // An unreadable profile does not make the score of the day fall back to the default goal: the saved score stays.
        if sleepGoalMinutes == nil, let existing {
            return .scored(isAfterFreeze ? try await freeze(existing, at: now) : existing)
        }
        switch outcome {
        case .measured(let result):
            // The pass that freezes first applies the fresh measure: a score written early on a partial night does not stay.
            var measured = DailyRecovery(result: result, night: tonight, now: now)
            measured.id = existing?.id ?? measured.id
            measured.createdAt = existing?.createdAt ?? now
            measured.adjustments = Self.adjustments(for: plannedDay, category: measured.category, keeping: existing)
            measured.originalSessionChosen = existing?.originalSessionChosen
            measured.frozenAt = isAfterFreeze ? now : nil
            if let existing, existing.isSameMeasure(as: measured) { return .scored(existing) }
            try await recovery.save(measured)
            return .scored(measured)
        case .needsCheckIn(let missing):
            guard let existing else { return .needsCheckIn(missing: missing) }
            return .scored(isAfterFreeze ? try await freeze(existing, at: now) : existing)
        }
    }

    /// Freezes the saved score as is: the noon pass has nothing fresher to apply to it.
    private func freeze(_ existing: DailyRecovery, at now: Date) async throws -> DailyRecovery {
        var frozen = existing
        frozen.frozenAt = now
        frozen.updatedAt = now
        try await recovery.save(frozen)
        return frozen
    }

    private func estimate(_ answers: CheckInAnswers, plannedDay: PlannedDay?, now: Date) async throws -> DailyRecovery {
        let day = calendar.startOfDay(for: now)
        let existing = try await stored(on: day)
        let isAfterFreeze = calendar.component(.hour, from: now) >= Self.freezeHour
        if existing?.frozenAt != nil || (isAfterFreeze && existing?.isEstimated == false) {
            throw DailyScoreError.frozen
        }
        let score = CheckInScorer.score(answers)
        let checkIn = CheckIn(day: day, answers: answers, score: score, createdAt: now, updatedAt: now)
        try await recovery.save(checkIn)
        if let existing, !existing.isEstimated {
            return try await applyFeeling(checkIn, to: existing, plannedDay: plannedDay, now: now)
        }
        let category = RecoveryCategory(score: score)
        let estimated = DailyRecovery(
            id: existing?.id ?? UUID(), day: day, score: score, category: category, isEstimated: true,
            missingFactors: Factor.allCases, calibration: .calibrating(nights: 0),
            adjustments: Self.adjustments(for: plannedDay, category: category, keeping: existing),
            frozenAt: isAfterFreeze ? now : nil,
            originalSessionChosen: existing?.originalSessionChosen,
            createdAt: existing?.createdAt ?? now, updatedAt: now)
        try await recovery.save(estimated)
        return estimated
    }

    /// The measured score, its feeling applied: the category can go down (and the session get lighter), never up.
    private func applyFeeling(_ checkIn: CheckIn, to measured: DailyRecovery, plannedDay: PlannedDay?,
                              now: Date) async throws -> DailyRecovery {
        guard let feeling = measured.feeling(checkIn) else { return measured }
        var adjusted = measured
        adjusted.score = feeling.score
        adjusted.category = RecoveryCategory(score: feeling.score)
        adjusted.adjustments = Self.adjustments(for: plannedDay, category: adjusted.category, keeping: measured)
        adjusted.updatedAt = now
        try await recovery.save(adjusted)
        return adjusted
    }

    private func checkIn(on day: Date) async throws -> CheckIn? {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return try await recovery.checkIns(from: day, to: next).first
    }

    /// The adjustments that the category imposes on the planned session; none on a rest day or without a program.
    /// An unreadable program (`plannedDay` at `nil`) keeps those of the score already saved.
    private static func adjustments(for plannedDay: PlannedDay?, category: RecoveryCategory,
                                    keeping existing: DailyRecovery?) -> [SessionAdjustment] {
        guard let plannedDay else { return existing?.adjustments ?? [] }
        guard let day = plannedDay.routineDay else { return [] }
        return SessionAdjuster.adjust(day, category: category).adjustments
    }

    private func stored(on day: Date) async throws -> DailyRecovery? {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return try await recovery.dailyRecoveries(from: day, to: next).first
    }

    private func yesterday(before day: Date) async throws -> DailyRecovery? {
        guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        return try await stored(on: previous)
    }
}

private extension DailyRecovery {
    /// True if `other` differs from this score only by its identity and write dates: saving it again would change nothing,
    /// except one more CloudKit write on each return to the Today tab.
    func isSameMeasure(as other: DailyRecovery) -> Bool {
        var comparable = other
        comparable.id = id
        comparable.createdAt = createdAt
        comparable.updatedAt = updatedAt
        return comparable == self
    }
}
