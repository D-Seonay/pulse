import Foundation
import PulseDomain
import PulseServices

/// What Today reads besides the score to talk about the live session: the session in progress, the recap of today's one, and
/// the history and settings of today's exercises, which let it state load increases without writing anything.
struct LiveReading {
    var inProgressTitle: String?
    var done: DoneCard?
    /// A run is finished today, whatever its source.
    var runDone = false
    var history: [ExerciseReference: [WorkoutSet]] = [:]
    var settings: [ExerciseReference: ExerciseSettings] = [:]
    /// The latest sessions of each of today's exercises: a return or repeated failures replace the increase.
    var recent: [ExerciseReference: [RecentExerciseSession]] = [:]
    /// Today's exercises on a plateau (`PlateauDetector`): their loads drop by 10%.
    var plateaus: Set<ExerciseReference> = []
    /// On a run day: the best recent effort, where the target pace comes from (`RunPaceReferences`); `nil` otherwise.
    var paceSource: RunPaceEffort?
}

extension TodayEnvironment {
    /// Reads the session in progress, today's recap and the exercise history of `plannedDay`, with their plateaus read from
    /// `directory`. A read that fails keeps the value of `previous`.
    func readLive(plannedDay: PlannedDay, previous: LiveReading, directory: ExerciseDirectory) async -> LiveReading {
        var reading = previous
        reading.inProgressTitle = await activeSession.current()?.title
        let start = calendar.startOfDay(for: now())
        if let end = calendar.date(byAdding: .day, value: 1, to: start),
           let today = try? await workouts.sessions(from: start, to: end) {
            reading.done = DoneCard.latest(in: today)
            reading.runDone = today.contains { $0.kind == .run && $0.status == .completed }
        }
        if case .run = plannedDay {
            reading.paceSource = await RunPaceReferences.best(workouts: workouts, store: runEfforts, now: now(), calendar: calendar)
        } else {
            reading.paceSource = nil
        }
        reading.history = [:]
        reading.settings = [:]
        reading.recent = [:]
        let references = plannedDay.routineDay?.exercises.map(\.exercise) ?? []
        let now = now()
        let from = calendar.date(byAdding: .day, value: -PlateauDetector.planningHistoryDays, to: now) ?? .distantPast
        if let sessions = try? await workouts.sessions(from: from, to: now) {
            reading.plateaus = PlateauDetector.plateaus(of: references, in: sessions, directory: directory, now: now,
                                                        calendar: calendar)
        }
        for reference in references {
            let history = (try? await workouts.lastSets(for: reference)) ?? previous.history[reference]
            reading.history[reference] = history
            reading.settings[reference] = (try? await exerciseSettings.settings(for: reference)) ?? previous.settings[reference]
            reading.recent[reference] = (try? await workouts.planningSessions(
                for: reference, startedBefore: .distantFuture, lastSets: history ?? []))
                ?? previous.recent[reference]
        }
        return reading
    }
}
