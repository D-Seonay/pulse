import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The Apple Health workouts other than run and ride (swimming, HIIT, sports, strength training from another app...), read from the
/// local cache on every computation: they count in the load and show in consistency and the month, without ever becoming
/// sessions. Not counted, to avoid counting twice: those Pulse wrote itself in Apple Health, those that
/// overlap a recorded session (the watch started during a Pulse session, an imported Hevy session), and the duplicate of a
/// workout written by two apps (`HealthWorkoutDuplicates`).
public struct HealthActivities: Sendable {
    private let cache: any HealthSampleCache
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let ownBundleIdentifier: String?

    public init(cache: any HealthSampleCache, profiles: any ProfileRepository, calendar: Calendar, ownBundleIdentifier: String?) {
        self.cache = cache
        self.profiles = profiles
        self.calendar = calendar
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    /// The load of the workouts started between `from` and `to`, except those that overlap one of the `sessions`; none if the
    /// cache is unreadable.
    public func loadSessions(from: Date, to: Date, excluding sessions: [WorkoutSession]) async -> [LoadSession] {
        let samples = await samples(from: from, to: to)
        guard !samples.isEmpty else { return [] }
        let birthDate = (try? await profiles.load())?.birthDate
        return Self.loadSessions(of: samples, excluding: sessions, ownBundleIdentifier: ownBundleIdentifier, birthDate: birthDate,
                                 calendar: calendar)
    }

    /// The starts of the workouts started between `from` and `to`, in order.
    public func starts(from: Date, to: Date) async -> [Date] {
        Self.counted(await samples(from: from, to: to), ownBundleIdentifier: ownBundleIdentifier).map(\.start).sorted()
    }

    private func samples(from: Date, to: Date) async -> [CachedHealthSample] {
        (try? await cache.samples(kind: .otherWorkout, from: from, to: to)) ?? []
    }

    // MARK: - Pur

    /// Minutes × RPE: the RPE comes from the average heart rate when it exists (`EstimatedRPE`), otherwise from the family.
    /// A workout without a duration, written by Pulse, or that overlaps a finished or abandoned session of `sessions`, does not
    /// count.
    public static func loadSessions(of samples: [CachedHealthSample], excluding sessions: [WorkoutSession] = [],
                                    ownBundleIdentifier: String?, birthDate: Date?, calendar: Calendar) -> [LoadSession] {
        let taken = sessions.filter { $0.status == .completed || $0.status == .abandoned }.map(interval)
        return counted(samples, ownBundleIdentifier: ownBundleIdentifier).compactMap { sample in
            let minutes = sample.durationMinutes ?? sample.end.timeIntervalSince(sample.start) / 60
            guard minutes > 0, !taken.contains(where: { overlaps(sample, $0) }) else { return nil }
            let maxHeartRate = EstimatedRPE.maxHeartRate(birthDate: birthDate, at: sample.start, calendar: calendar)
            let rpe = EstimatedRPE.rpe(averageHeartRate: sample.averageHeartRate, maxHeartRate: maxHeartRate)
                ?? WorkoutFamily(storedValue: sample.value).defaultRPE
            return LoadSession(date: sample.start, minutes: minutes, rpe: rpe)
        }
    }

    static func isCounted(_ sample: CachedHealthSample, ownBundleIdentifier: String?) -> Bool {
        ownBundleIdentifier == nil || sample.sourceBundleID != ownBundleIdentifier
    }

    /// The workouts that count: not Pulse's, and only one of those that two apps wrote.
    static func counted(_ samples: [CachedHealthSample], ownBundleIdentifier: String?) -> [CachedHealthSample] {
        HealthWorkoutDuplicates.resolve(samples.filter { isCounted($0, ownBundleIdentifier: ownBundleIdentifier) })
    }

    /// The time of a session: from its start to its end, otherwise to its start plus its duration.
    private static func interval(of session: WorkoutSession) -> (start: Date, end: Date) {
        let end = session.endedAt ?? session.startedAt.addingTimeInterval((session.durationMinutes ?? 0) * 60)
        return (session.startedAt, max(end, session.startedAt))
    }

    private static func overlaps(_ sample: CachedHealthSample, _ session: (start: Date, end: Date)) -> Bool {
        sample.start < session.end && session.start < sample.end
    }
}
