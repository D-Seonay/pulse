import Foundation
import PulseDomain

/// Recognizes, among the sessions of the export, those already in the database (#209). The Hevy export has no time zone: its
/// times are read in the device's, and the same file imported again elsewhere (trip, second device) gives other instants.
/// A session is therefore recognized in two ways:
/// - same title and start within the same minute: the import made in this time zone;
/// - otherwise, same title, start shifted by a time zone offset (a multiple of 15 min, 26 h at most) and same sets: the
///   import made from another time zone. The offset kept is the one shared by the most sessions of the file, not the one
///   closest to each: two identical sessions 24 h apart, imported again with a 17 h shift, do not cross. The next offsets
///   then serve what remains (the gap between two time zones changes by an hour with daylight saving time). Each session
///   in the database serves only once: a new session, identical to another, stays to import.
enum HevyDuplicates {
    /// The largest gap between two time zones (UTC−12 to UTC+14).
    static let maxShift: TimeInterval = 26 * 3_600
    /// Time zone offsets are multiples of 15 minutes.
    private static let shiftStepMinutes = 15

    /// For each session of `workouts`, the identifier of the session in the database that is its import, or `nil` if it is new.
    /// `claimed`: sessions in the database already recognized (by a previous preview), which an offset can no longer designate.
    static func matches(_ workouts: [HevyWorkout], in sessions: [WorkoutSession], claimed: Set<UUID> = []) -> [UUID?] {
        let imported = sessions.filter { $0.source == .hevy }
        var byMinute: [SessionKey: UUID] = [:]
        for session in imported {
            byMinute[SessionKey(title: session.title, startedAt: session.startedAt)] = session.id
        }
        var result = workouts.map { byMinute[SessionKey(title: $0.title, startedAt: $0.startedAt)] }
        var taken = claimed.union(result.compactMap { $0 })
        var pairs: [Int: [(workout: Int, session: UUID)]] = [:]
        for (index, workout) in workouts.enumerated() where result[index] == nil {
            for session in imported where !taken.contains(session.id) && isShiftedImport(session, of: workout) {
                pairs[minute(session.startedAt) - minute(workout.startedAt), default: []].append((index, session.id))
            }
        }
        // The offset that pairs the most sessions first (on a tie, the smallest), then the next ones on what remains.
        while let best = pairs.map({ (shift: $0.key, found: free($0.value, result, taken)) })
            .max(by: { ($0.found.count, -abs($0.shift), $0.shift) < ($1.found.count, -abs($1.shift), $1.shift) }),
            !best.found.isEmpty {
            for pair in best.found {
                result[pair.workout] = pair.session
                taken.insert(pair.session)
            }
            pairs[best.shift] = nil
        }
        return result
    }

    /// The pairs of one offset still possible, an export session and a database session serving only once.
    private static func free(_ pairs: [(workout: Int, session: UUID)], _ result: [UUID?],
                             _ taken: Set<UUID>) -> [(workout: Int, session: UUID)] {
        var (workouts, sessions): (Set<Int>, Set<UUID>) = ([], taken)
        return pairs.filter { result[$0.workout] == nil && !workouts.contains($0.workout) && !sessions.contains($0.session) }
            .filter { workouts.insert($0.workout).inserted && sessions.insert($0.session).inserted }
    }

    /// The title and start minute of an export session: two sessions that share them make only one in the database.
    static func sameMinuteKey(of workout: HevyWorkout) -> String {
        "\(minute(workout.startedAt))|\(workout.title)"
    }

    /// True when `session` can be the import of `workout` made from another time zone: same title, start shifted by a time zone
    /// offset, and its sets are those of `workout`, except for exercises ignored at import.
    static func isShiftedImport(_ session: WorkoutSession, of workout: HevyWorkout) -> Bool {
        guard session.source == .hevy, session.title == workout.title, distance(session, workout) <= maxShift else { return false }
        let shift = minute(session.startedAt) - minute(workout.startedAt)
        guard shift != 0, shift.isMultiple(of: shiftStepMinutes) else { return false }
        let stored = session.sets.sorted { $0.order < $1.order }.map(SetValues.init)
        let blocks = workout.exercises.map { $0.sets.filter(HevySessionBuilder.hasValues).map(SetValues.init) }
        return !stored.isEmpty && holds(stored, blocks: blocks)
    }

    private static func distance(_ session: WorkoutSession, _ workout: HevyWorkout) -> TimeInterval {
        abs(session.startedAt.timeIntervalSince(workout.startedAt))
    }

    private static func minute(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 60).rounded(.down))
    }

    /// True when `stored` is the sequence of sets of some blocks of `blocks`, taken whole and in order: the import keeps or
    /// ignores an exercise entirely. `reachable[n]`: the first `n` sets of `stored` can be obtained with the blocks already seen.
    private static func holds(_ stored: [SetValues], blocks: [[SetValues]]) -> Bool {
        var reachable = [true] + Array(repeating: false, count: stored.count)
        for block in blocks where !block.isEmpty {
            for start in stride(from: stored.count - block.count, through: 0, by: -1) where reachable[start] {
                if Array(stored[start..<start + block.count]) == block { reachable[start + block.count] = true }
            }
        }
        return reachable[stored.count]
    }

    private struct SessionKey: Hashable {
        let title: String
        let minute: Int

        init(title: String, startedAt: Date) {
            self.title = title
            minute = HevyDuplicates.minute(startedAt)
        }
    }

    /// What a set keeps from the export, on both sides of the comparison.
    private struct SetValues: Equatable {
        let weightKg: Double?
        let reps: Int?
        let durationSeconds: Int?
        let rpe: Double?
        let type: SetType

        init(_ set: WorkoutSet) {
            weightKg = set.actualWeightKg
            reps = set.actualReps
            durationSeconds = set.durationSeconds
            rpe = set.rpe
            type = set.setType
        }

        init(_ row: HevyRow) {
            weightKg = row.weightKg
            reps = row.reps
            durationSeconds = row.durationSeconds
            rpe = row.rpe
            type = HevySessionBuilder.setType(row.setType)
        }
    }
}
