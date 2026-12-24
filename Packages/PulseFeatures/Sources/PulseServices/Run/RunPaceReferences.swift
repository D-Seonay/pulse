import Foundation
import PulseDomain

/// The efforts that the target pace of planned runs comes from: the best segments already computed for runs (5 km, 10 km,
/// half marathon, cache filled at the end of a run and in the day pass) and each whole outing at its average pace, like the
/// run records in Stats. Nothing is written, no track is read again.
public enum RunPaceReferences {
    /// The efforts of the finished runs in `sessions`: their segments from the cache, then the whole outing (distance and duration).
    public static func efforts(sessions: [WorkoutSession], segments: [UUID: RunBestEfforts]) -> [RunPaceEffort] {
        sessions.filter { $0.kind == .run && $0.status == .completed }.flatMap { run -> [RunPaceEffort] in
            var efforts = (segments[run.id]?.efforts ?? []).filter { $0.seconds > 0 }.map {
                RunPaceEffort(meters: $0.meters, seconds: $0.seconds, date: run.startedAt)
            }
            if let meters = run.distanceMeters, let minutes = run.durationMinutes, minutes > 0 {
                efforts.append(RunPaceEffort(meters: meters, seconds: minutes * 60, date: run.startedAt))
            }
            return efforts
        }
    }

    /// The best usable effort of the last 180 days (`RunPaceEffort.best`), read from the session headers and the cache
    /// of segments; `nil` with no usable effort or if the sessions cannot be read. Without a cache, only whole outings
    /// count.
    public static func best(workouts: any WorkoutRepository, store: (any RunBestEffortStore)?, now: Date,
                            calendar: Calendar) async -> RunPaceEffort? {
        let start = calendar.date(byAdding: .day, value: -RunPaceEffort.windowDays, to: now) ?? .distantPast
        guard let sessions = try? await workouts.sessionHeaders(from: start, to: now) else { return nil }
        let segments = await store?.all() ?? [:]
        return RunPaceEffort.best(of: efforts(sessions: sessions, segments: segments), now: now, calendar: calendar)
    }
}
