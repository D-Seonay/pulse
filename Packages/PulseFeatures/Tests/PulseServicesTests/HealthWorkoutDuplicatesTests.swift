import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// A workout written to Apple Health by two apps counts only once (#198).
struct HealthWorkoutDuplicatesTests {
    private let garmin = "com.garmin.connect.mobile"
    private let strava = "com.strava.stravaride"

    private func run(_ uuid: String, at text: String, minutes: Double = 45, bundle: String?, distance: Double? = nil,
                     heartRate: Double? = nil, kind: HealthSampleKind = .run, family: WorkoutFamily? = nil) -> CachedHealthSample {
        let start = TestClock.date(text)
        return CachedHealthSample(kind: kind, start: start, end: start.addingTimeInterval(minutes * 60),
                                  value: family.map { Double($0.rawValue) }, distanceMeters: distance, averageHeartRate: heartRate,
                                  durationMinutes: minutes, healthKitUUID: uuid, sourceBundleID: bundle, fetchedAt: start)
    }

    private func kept(_ samples: [CachedHealthSample], protected: Set<String> = []) -> [String] {
        HealthWorkoutDuplicates.resolve(samples) { protected.contains($0.healthKitUUID ?? "") }.compactMap(\.healthKitUUID)
    }

    /// The same outing written by Garmin Connect and by Strava: the one that carries the distance and the heart rate stays.
    @Test func theSameRunFromTwoAppsIsKeptOnce() {
        let bare = run("garmin", at: "2026-11-18T07:30", bundle: garmin)
        let rich = run("strava", at: "2026-11-18T07:31", minutes: 44, bundle: strava, distance: 8_200, heartRate: 152)
        #expect(kept([bare, rich]) == ["strava"])
        #expect(kept([rich, bare]) == ["strava"])
    }

    /// On equal richness, the longest stays, then the one that started earliest: the choice does not depend on the reading order.
    @Test func equalDuplicatesKeepTheLongestThenTheEarliest() {
        let long = run("long", at: "2026-11-18T07:30", minutes: 46, bundle: garmin, distance: 8_200, heartRate: 150)
        let short = run("short", at: "2026-11-18T07:30", minutes: 45, bundle: strava, distance: 8_200, heartRate: 150)
        #expect(kept([short, long]) == ["long"])
        let early = run("early", at: "2026-11-18T07:29", bundle: garmin)
        let late = run("late", at: "2026-11-18T07:30", bundle: strava)
        #expect(kept([late, early]) == ["early"])
    }

    /// The threshold is the one of `RunDuplicates`: half of the shortest. 30 min shared out of 60 merge, 15 do not.
    @Test func aPartialOverlapMergesFromHalfOfTheShortest() {
        let first = run("a", at: "2026-11-18T07:00", minutes: 60, bundle: garmin, heartRate: 150)
        #expect(kept([first, run("b", at: "2026-11-18T07:30", minutes: 60, bundle: strava)]) == ["a"])
        #expect(kept([first, run("b", at: "2026-11-18T07:45", minutes: 60, bundle: strava)]) == ["a", "b"])
        #expect(HealthWorkoutDuplicates.minimumOverlap == RunDuplicates.minimumOverlap)
    }

    /// Two real sessions close to each other, from different apps: a warmup then the outing, a minute later. Nothing merges.
    @Test func twoRealSessionsCloseToEachOtherAreBothKept() {
        let warmup = run("warmup", at: "2026-11-18T07:00", minutes: 15, bundle: garmin)
        let main = run("main", at: "2026-11-18T07:16", minutes: 45, bundle: strava, distance: 9_000, heartRate: 160)
        let evening = run("evening", at: "2026-11-18T18:00", minutes: 30, bundle: strava)
        #expect(kept([warmup, main, evening]) == ["warmup", "main", "evening"])
    }

    /// The same app does not write the same session twice: two workouts from the same source stay (intervals split up).
    @Test func workoutsFromTheSameSourceNeverMerge() {
        let whole = run("whole", at: "2026-11-18T07:00", minutes: 60, bundle: garmin)
        let part = run("part", at: "2026-11-18T07:10", minutes: 20, bundle: garmin)
        #expect(kept([whole, part]) == ["whole", "part"])
    }

    /// With no known source (a sample cached before it was read), we cannot tell: nothing merges.
    @Test func anUnknownSourceNeverMerges() {
        let known = run("known", at: "2026-11-18T07:30", bundle: garmin)
        let unknown = run("unknown", at: "2026-11-18T07:30", bundle: nil)
        #expect(kept([known, unknown]) == ["known", "unknown"])
    }

    /// The type must be the same: a run and a bike ride, or a HIIT and a walk, do not merge.
    @Test func differentTypesNeverMerge() {
        let running = run("run", at: "2026-11-18T07:30", bundle: garmin)
        let riding = run("ride", at: "2026-11-18T07:30", bundle: strava, kind: .ride)
        #expect(kept([running, riding]) == ["run", "ride"])
        let hiit = run("hiit", at: "2026-11-18T12:00", bundle: garmin, kind: .otherWorkout, family: .intermittent)
        let walk = run("walk", at: "2026-11-18T12:00", bundle: strava, kind: .otherWorkout, family: .walking)
        let sameHiit = run("hiit2", at: "2026-11-18T12:01", bundle: strava, heartRate: 150, kind: .otherWorkout, family: .intermittent)
        #expect(kept([hiit, walk]) == ["hiit", "walk"])
        #expect(kept([hiit, sameHiit]) == ["hiit2"])
    }

    /// Three apps for the same outing: only one stays. A chain A–B–C where A and C do not touch does not merge everything.
    @Test func mergingIsNotTransitive() {
        let first = run("a", at: "2026-11-18T07:00", minutes: 40, bundle: garmin, heartRate: 150)
        let middle = run("b", at: "2026-11-18T07:20", minutes: 40, bundle: strava)
        let last = run("c", at: "2026-11-18T07:40", minutes: 40, bundle: garmin, heartRate: 150)
        #expect(kept([first, middle, last]) == ["a", "c"])
        let third = run("third", at: "2026-11-18T07:00", minutes: 40, bundle: "com.nike.nikeplus-gps")
        #expect(kept([first, run("b2", at: "2026-11-18T07:00", minutes: 40, bundle: strava), third]) == ["a"])
    }

    /// A session that carries an RPE or a note entered in Pulse is never removed, even if poorer than its duplicate.
    @Test func aProtectedDuplicateIsNeverDropped() {
        let bare = run("garmin", at: "2026-11-18T07:30", bundle: garmin)
        let rich = run("strava", at: "2026-11-18T07:31", minutes: 44, bundle: strava, distance: 8_200, heartRate: 152)
        #expect(kept([bare, rich], protected: ["garmin"]) == ["garmin"])
        #expect(kept([bare, rich], protected: ["garmin", "strava"]) == ["garmin", "strava"])
    }

    // MARK: - Load

    @Test func anActivityWrittenByTwoAppsCountsOnceInTheLoad() {
        let garminSwim = run("g", at: "2026-11-18T12:00", minutes: 60, bundle: garmin, kind: .otherWorkout, family: .endurance)
        let stravaSwim = run("s", at: "2026-11-18T12:00", minutes: 60, bundle: strava, kind: .otherWorkout, family: .endurance)
        let loads = HealthActivities.loadSessions(of: [garminSwim, stravaSwim], ownBundleIdentifier: nil, birthDate: nil,
                                                  calendar: TestClock.calendar)
        #expect(loads.count == 1)
    }
}
