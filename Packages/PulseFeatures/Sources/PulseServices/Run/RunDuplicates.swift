import Foundation
import PulseDomain

/// The duplicates of a Pulse run that the watch recorded too (spec V2a §5.3).
public enum RunDuplicates {
    /// The share of the shorter run's duration that an overlap must cover to make a duplicate.
    public static let minimumOverlap = 0.5

    /// Removes the `appleHealth` runs that overlap a `pulse` run by at least 50% of the shorter one, and fills in memory
    /// the missing heart rate and estimated RPE of the Pulse run from the first duplicate. The result keeps the order received.
    public static func resolve(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        let pulseRuns = sessions.filter(isPulseRun)
        guard !pulseRuns.isEmpty else { return sessions }
        let watchRuns = sessions.filter { $0.source == .appleHealth && $0.kind == .run }.sorted { $0.startedAt < $1.startedAt }
        var hidden = Set<UUID>()
        var borrowed: [UUID: WorkoutSession] = [:]
        for pulse in pulseRuns {
            for watch in watchRuns where overlaps(pulse, watch) {
                hidden.insert(watch.id)
                if borrowed[pulse.id] == nil { borrowed[pulse.id] = watch }
            }
        }
        return sessions.filter { !hidden.contains($0.id) }.map { session in
            guard let duplicate = borrowed[session.id] else { return session }
            var filled = session
            filled.averageHeartRate = filled.averageHeartRate ?? duplicate.averageHeartRate
            filled.estimatedRPE = filled.estimatedRPE ?? duplicate.estimatedRPE
            return filled
        }
    }

    static func isPulseRun(_ session: WorkoutSession) -> Bool {
        session.source == .pulse && session.kind == .run
    }

    /// The end of a run: `endedAt`, or failing that the start plus the duration; with neither, the start (zero duration).
    static func end(of session: WorkoutSession) -> Date {
        if let endedAt = session.endedAt { return endedAt }
        return session.startedAt.addingTimeInterval((session.durationMinutes ?? 0) * 60)
    }

    private static func overlaps(_ lhs: WorkoutSession, _ rhs: WorkoutSession) -> Bool {
        let shortest = min(end(of: lhs).timeIntervalSince(lhs.startedAt), end(of: rhs).timeIntervalSince(rhs.startedAt))
        guard shortest > 0 else { return false }
        let common = min(end(of: lhs), end(of: rhs)).timeIntervalSince(max(lhs.startedAt, rhs.startedAt))
        return common > 0 && common >= shortest * minimumOverlap
    }
}
