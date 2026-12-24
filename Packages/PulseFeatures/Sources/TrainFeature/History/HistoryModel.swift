import Foundation
import Observation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// A session of the history, summarized for its row.
public struct HistoryLine: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var date: Date
    public var durationMinutes: Int?
    /// The sets other than warm-up.
    public var workingSets: Int
    public var tonnageKg: Double
    public var recordCount: Int
    /// True for a session imported from Hevy.
    public var isImported: Bool
    public var isAbandoned: Bool
    /// The exercises that reached their goal of the day out of those that had one.
    public var goals: GoalTally

    public init(id: UUID, title: String, date: Date, durationMinutes: Int?, workingSets: Int, tonnageKg: Double, recordCount: Int,
                isImported: Bool, isAbandoned: Bool, goals: GoalTally = GoalTally()) {
        self.id = id
        self.title = title
        self.date = date
        self.durationMinutes = durationMinutes
        self.workingSets = workingSets
        self.tonnageKg = tonnageKg
        self.recordCount = recordCount
        self.isImported = isImported
        self.isAbandoned = isAbandoned
        self.goals = goals
    }
}

/// The sessions of a month, from the most recent to the oldest.
public struct HistoryMonth: Identifiable, Equatable, Sendable {
    /// « octobre 2026 ».
    public var title: String
    public var sessions: [HistoryLine]

    public init(title: String, sessions: [HistoryLine]) {
        self.title = title
        self.sessions = sessions
    }

    public var id: String { title }
}

/// The history of strength sessions, finished or abandoned, grouped by month (spec M4 §12), Pulse sessions and sessions
/// imported from Hevy mixed.
@MainActor
@Observable
public final class HistoryModel {
    public private(set) var months: [HistoryMonth] = []
    /// True once the history has been read, whether it is empty or not.
    public private(set) var hasLoaded = false
    public private(set) var hasImportedSessions = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let environment: TrainEnvironment

    public init(environment: TrainEnvironment) {
        self.environment = environment
    }

    /// Reloads the sessions. If the read fails, the screen keeps its last state and shows an error.
    public func load() async {
        do {
            let sessions = try await environment.workouts.sessions(from: .distantPast, to: .distantFuture)
            let userExercises = try await environment.userExercises.all(includeArchived: true)
            let directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
            let shown = sessions
                .filter { $0.kind == .strength && ($0.status == .completed || $0.status == .abandoned) }
                .sorted { $0.startedAt > $1.startedAt }
            months = grouped(shown.map { line(for: $0, directory: directory) })
            hasImportedSessions = shown.contains { $0.source == .hevy }
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire ton historique.", bundle: .module)
        }
        hasLoaded = true
    }

    /// Deletes all sessions imported from Hevy, recomputes the records, reloads the history and returns the number of sessions
    /// deleted. The view asks for confirmation first.
    public func removeImported() async throws -> Int {
        let removed = try await environment.importer.removeImportedSessions()
        await load()
        return removed
    }

    /// « lun. 27 oct. », in the calendar of the environment.
    public func dateText(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.abbreviated).day().month(.abbreviated) }
    }

    /// « lundi 27 octobre » spelled out, for VoiceOver.
    public func spokenDateText(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.wide).day().month(.wide) }
    }

    // MARK: - Internal

    private func line(for session: WorkoutSession, directory: ExerciseDirectory) -> HistoryLine {
        let working = session.sets.filter { $0.setType != .warmup }
        return HistoryLine(
            id: session.id, title: session.title, date: session.startedAt, durationMinutes: Self.durationMinutes(of: session),
            workingSets: working.count, tonnageKg: SessionTonnage.kilograms(of: session.sets, loadKind: directory.loadKind(of:)),
            recordCount: working.filter(\.isPersonalRecord).count, isImported: session.source == .hevy,
            isAbandoned: session.status == .abandoned, goals: SessionGoals.tally(of: session.sets, loadKind: directory.loadKind(of:)))
    }

    static func durationMinutes(of session: WorkoutSession) -> Int? {
        if let minutes = session.durationMinutes { return Int(minutes.rounded()) }
        return session.endedAt.map { Int(($0.timeIntervalSince(session.startedAt) / 60).rounded()) }
    }

    /// Groups the already sorted lines by month, in the same order.
    private func grouped(_ lines: [HistoryLine]) -> [HistoryMonth] {
        let calendar = environment.calendar
        var result: [HistoryMonth] = []
        var currentMonth: DateComponents?
        for line in lines {
            let month = calendar.dateComponents([.year, .month], from: line.date)
            if month == currentMonth, !result.isEmpty {
                result[result.count - 1].sessions.append(line)
            } else {
                currentMonth = month
                result.append(HistoryMonth(title: monthTitle(of: line.date), sessions: [line]))
            }
        }
        return result
    }

    /// « octobre 2026 », with the calendar of the environment and the French locale.
    private func monthTitle(of date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = environment.calendar
        formatter.timeZone = environment.calendar.timeZone
        formatter.locale = PulseLocale.current
        formatter.setLocalizedDateFormatFromTemplate("LLLLyyyy")
        return formatter.string(from: date)
    }
}
