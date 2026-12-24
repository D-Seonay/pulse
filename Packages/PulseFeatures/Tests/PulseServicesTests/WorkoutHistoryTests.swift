import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// A workout source that returns the prepared answer per type; `nil`: the read fails.
private actor ScriptedWorkoutSource: HealthWorkoutSource {
    struct Failure: Error {}

    var runs: [CachedHealthSample]? = []
    var rides: [CachedHealthSample]? = []
    var deleted: [String] = []
    /// True: the source always returns a full read, as when the stored anchor is unreadable.
    var alwaysFullRead = false
    private var anchors: [WorkoutSignal: [Data?]] = [:]

    /// The anchors received for the type, in read order.
    func anchorsSeen(for signal: WorkoutSignal) -> [Data?] {
        anchors[signal] ?? []
    }

    func set(runs: [CachedHealthSample]?, deleted: [String] = []) {
        self.runs = runs
        self.deleted = deleted
    }

    func set(alwaysFullRead: Bool) {
        self.alwaysFullRead = alwaysFullRead
    }

    func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        anchors[signal, default: []].append(anchor)
        guard let added = signal == .run ? runs : rides else { throw Failure() }
        return HealthSampleChanges(kind: signal.kind, added: added, deletedHealthKitUUIDs: signal == .run ? deleted : [],
                                   anchor: Data("a".utf8), isFullRead: anchor == nil || alwaysFullRead)
    }
}

struct WorkoutHistoryTests {
    private let source = ScriptedWorkoutSource()
    private let cache = InMemoryHealthSampleCache()
    private let workouts = InMemoryWorkoutRepository()
    private let profiles = InMemoryProfileRepository()
    private let windows = InMemoryHealthReadWindowStore()
    private let now = TestClock.date("2026-11-20T12:00")

    private var history: WorkoutHistory {
        WorkoutHistory(source: source, cache: cache, workouts: workouts, profiles: profiles, windows: windows,
                       calendar: TestClock.calendar)
    }

    private var historyIgnoringPulse: WorkoutHistory {
        WorkoutHistory(source: source, cache: cache, workouts: workouts, profiles: profiles, windows: windows,
                       calendar: TestClock.calendar, ownBundleIdentifier: "fr.seonay.pulse")
    }

    private func run(_ uuid: String, at text: String, heartRate: Double? = 150) -> CachedHealthSample {
        let start = TestClock.date(text)
        return CachedHealthSample(kind: .run, start: start, end: start.addingTimeInterval(45 * 60), distanceMeters: 8_200,
                                  averageHeartRate: heartRate, durationMinutes: 45, healthKitUUID: uuid, fetchedAt: start)
    }

    private func imported() async throws -> [WorkoutSession] {
        try await workouts.sessions(from: .distantPast, to: .distantFuture)
    }

    @Test func ownWorkoutsAreNotImported() async throws {
        var own = run("own", at: "2026-11-17T07:30")
        own.sourceBundleID = "fr.seonay.pulse"
        let watch = run("watch", at: "2026-11-18T07:30")
        await source.set(runs: [own, watch])

        // Without a filter, both are imported: the workout written by Pulse becomes one more session.
        await history.refresh(now: now)
        #expect(try await imported().count == 2)

        // With the filter, the session already imported from this source is deleted as « disparue ».
        #expect(await historyIgnoringPulse.refresh(now: now))
        #expect(try await imported().compactMap(\.healthKitUUID) == ["watch"])
    }

    @Test func ownWorkoutsAreNotImportedOnAFreshInstall() async throws {
        var own = run("own", at: "2026-11-17T07:30")
        own.sourceBundleID = "fr.seonay.pulse"
        await source.set(runs: [own])
        await historyIgnoringPulse.refresh(now: now)
        #expect(try await imported().isEmpty)
    }

    @Test func newRunsBecomeAppleHealthSessions() async throws {
        try await profiles.save(UserProfile(birthDate: TestClock.date("1996-11-20T00:00")))
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])

        #expect(await history.refresh(now: now))
        let sessions = try await imported()
        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.source == .appleHealth && session.kind == .run && session.status == .completed)
        #expect(session.title == "Course" && session.durationMinutes == 45 && session.distanceMeters == 8_200)
        #expect(session.healthKitUUID == "r1")
        // 150 / 187 = 0,80 → 7.
        #expect(session.estimatedRPE == 7)
    }

    @Test func aSecondPassChangesNothingAndKeepsWhatWasTypedInPulse() async throws {
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        var session = try #require(try await imported().first)
        session.overallRPE = 8
        session.note = "Jambes lourdes"
        try await workouts.save(session)

        await source.set(runs: [])
        #expect(await !history.refresh(now: now))
        let kept = try #require(try await imported().first)
        #expect(kept.overallRPE == 8 && kept.note == "Jambes lourdes" && kept.id == session.id)
    }

    @Test func aRunDeletedInHealthRemovesItsSession() async throws {
        await source.set(runs: [run("r1", at: "2026-11-17T07:30"), run("r2", at: "2026-11-18T07:30")])
        await history.refresh(now: now)
        await source.set(runs: [], deleted: ["r1"])

        #expect(await history.refresh(now: now))
        #expect(try await imported().map(\.healthKitUUID) == ["r2"])
    }

    @Test func aFailedReadKeepsSessions() async throws {
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        await source.set(runs: nil)

        #expect(await !history.refresh(now: now))
        #expect(try await imported().count == 1)
    }

    @Test func pulseSessionsAndOldImportsAreNeverTouched() async throws {
        let strength = PlanningFixtures.session("2026-11-17T18:00")
        var old = PlanningFixtures.session("2025-08-01T07:00", kind: .run, source: .appleHealth)
        old.healthKitUUID = "old"
        try await workouts.save(strength)
        try await workouts.save(old)
        await source.set(runs: [])

        await history.refresh(now: now)
        #expect(try await imported().count == 2)
    }

    @Test func runWithoutHeartRateHasNoEstimatedRPE() {
        let session = WorkoutHistory.session(from: run("r1", at: "2026-11-17T07:30", heartRate: nil), signal: .run, existing: nil,
                                             maxHeartRate: 190, now: now)
        #expect(session.estimatedRPE == nil)
    }

    @Test func storedNarrowWindowForcesOneFullRead() async throws {
        try await cache.saveAnchor(Data("old".utf8), for: .run)
        windows.save(days: 60, for: .run)
        await source.set(runs: [run("r1", at: "2026-03-01T08:00")])
        await history.refresh(now: now)
        // The anchor is ignored once, then the widened window is kept.
        #expect(await source.anchorsSeen(for: .run) == [nil])
        #expect(windows.days(for: .run) == WorkoutHistory.historyDays)
        #expect(try await imported().map(\.healthKitUUID) == ["r1"])
        await history.refresh(now: now)
        #expect(await source.anchorsSeen(for: .run).last == .some(Data("a".utf8)))
    }

    @Test func failedWideningIsRetried() async throws {
        try await cache.saveAnchor(Data("old".utf8), for: .run)
        windows.save(days: 60, for: .run)
        await source.set(runs: nil)
        await history.refresh(now: now)
        #expect(windows.days(for: .run) == 60)
        await source.set(runs: [run("r1", at: "2026-03-01T08:00")])
        await history.refresh(now: now)
        #expect(await source.anchorsSeen(for: .run).last == .some(nil))
        #expect(windows.days(for: .run) == 365)
    }

    @Test func fullReReadKeepsWhatWasTypedOnAnImportedRun() async throws {
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        var session = try #require(try await imported().first)
        session.overallRPE = 9
        session.note = "Course difficile"
        try await workouts.save(session)

        // The window goes back to 60 days (update from a version before M7): full read, same workout.
        windows.save(days: 60, for: .run)
        await history.refresh(now: now)
        let sessions = try await imported()
        #expect(sessions.count == 1)
        let kept = try #require(sessions.first)
        #expect(kept.id == session.id && kept.healthKitUUID == "r1")
        #expect(kept.overallRPE == 9 && kept.note == "Course difficile")
        #expect(windows.days(for: .run) == WorkoutHistory.historyDays)
    }

    @Test func emptyWideningReadKeepsSessionsAndIsRetried() async throws {
        // Workout access revoked: the widening read returns nothing, but the cache kept some.
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        var session = try #require(try await imported().first)
        session.overallRPE = 8
        try await workouts.save(session)
        windows.save(days: 60, for: .run)
        await source.set(runs: [])

        #expect(await !history.refresh(now: now))
        #expect(try await imported().map(\.healthKitUUID) == ["r1"])
        #expect(try await imported().first?.overallRPE == 8)
        #expect(windows.days(for: .run) == 60)
        // Retried on the next run: still a full read, with no anchor.
        await history.refresh(now: now)
        #expect(await source.anchorsSeen(for: .run).suffix(2) == [nil, nil])
        #expect(try await imported().count == 1)
    }

    @Test func emptyFullReadWithCurrentWindowKeepsSessions() async throws {
        // Window up to date, but the anchor is unreadable: the source rereads everything and returns nothing (access revoked).
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        #expect(windows.days(for: .run) == WorkoutHistory.historyDays)
        await source.set(runs: [])
        await source.set(alwaysFullRead: true)

        #expect(await !history.refresh(now: now))
        #expect(try await imported().map(\.healthKitUUID) == ["r1"])
        #expect(try await cache.samples(kind: .run, from: .distantPast, to: .distantFuture).count == 1)
    }

    @Test func syncedSessionsSurviveAnEmptyFullReadWithAnEmptyCache() async throws {
        // Second device or reinstall: imported sessions arrive through iCloud, the local cache is empty.
        var synced = PlanningFixtures.session("2026-11-17T07:30", kind: .run, source: .appleHealth)
        synced.healthKitUUID = "r1"
        synced.overallRPE = 8
        try await workouts.save(synced)
        await source.set(runs: [])

        #expect(await !history.refresh(now: now))
        #expect(try await imported().map(\.id) == [synced.id])
        #expect(windows.days(for: .run) == nil)
    }

    @Test func sessionsSharingAHealthKitUUIDKeepTheOneWithUserData() async throws {
        var oldest = PlanningFixtures.session("2026-11-17T07:30", kind: .run, source: .appleHealth)
        oldest.healthKitUUID = "r1"
        oldest.createdAt = TestClock.date("2026-11-17T09:00")
        var rated = oldest
        rated.id = UUID()
        rated.createdAt = TestClock.date("2026-11-18T09:00")
        rated.note = "Jambes lourdes"
        var newest = oldest
        newest.id = UUID()
        newest.createdAt = TestClock.date("2026-11-19T09:00")
        for session in [newest, oldest, rated] { try await workouts.save(session) }
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])

        #expect(await history.refresh(now: now))
        let sessions = try await imported()
        #expect(sessions.map(\.id) == [rated.id])
        #expect(sessions.first?.note == "Jambes lourdes")
    }

    @Test func sessionsSharingAHealthKitUUIDWithoutUserDataKeepTheOldest() async throws {
        var oldest = PlanningFixtures.session("2026-11-17T07:30", kind: .run, source: .appleHealth)
        oldest.healthKitUUID = "r1"
        oldest.createdAt = TestClock.date("2026-11-17T09:00")
        var copy = oldest
        copy.id = UUID()
        copy.createdAt = TestClock.date("2026-11-18T09:00")
        try await workouts.save(copy)
        try await workouts.save(oldest)
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])

        #expect(await history.refresh(now: now))
        #expect(try await imported().map(\.id) == [oldest.id])
    }

    @Test func emptyFirstReadWithEmptyCacheIsRetained() async throws {
        await source.set(runs: [])
        await history.refresh(now: now)
        #expect(windows.days(for: .run) == WorkoutHistory.historyDays)
    }

    @Test func failedWideningKeepsImportedSessions() async throws {
        await source.set(runs: [run("r1", at: "2026-11-17T07:30")])
        await history.refresh(now: now)
        windows.save(days: 60, for: .run)
        await source.set(runs: nil)
        await history.refresh(now: now)
        #expect(try await imported().map(\.healthKitUUID) == ["r1"])
    }

    @Test func runsOlderThanTwoMonthsSurviveAlignment() async throws {
        await source.set(runs: [run("old", at: "2026-02-10T08:00"), run("new", at: "2026-11-10T08:00")])
        await history.refresh(now: now)
        await history.refresh(now: now)
        #expect(try await imported().compactMap(\.healthKitUUID).sorted() == ["new", "old"])
    }

    @Test func windowStoreIsKeptPerKind() {
        windows.save(days: 365, for: .run)
        #expect(windows.days(for: .run) == 365)
        #expect(windows.days(for: .ride) == nil)
    }
}

/// A workout written by two apps (#198): the import makes only one session of it.
struct WorkoutHistorySourceDuplicatesTests {
    private let source = ScriptedWorkoutSource()
    private let workouts = InMemoryWorkoutRepository()
    private let now = TestClock.date("2026-11-20T12:00")

    private var history: WorkoutHistory {
        WorkoutHistory(source: source, cache: InMemoryHealthSampleCache(), workouts: workouts, profiles: InMemoryProfileRepository(),
                       windows: InMemoryHealthReadWindowStore(), calendar: TestClock.calendar)
    }

    private func run(_ uuid: String, at text: String, bundle: String, heartRate: Double? = nil,
                     distance: Double? = nil) -> CachedHealthSample {
        let start = TestClock.date(text)
        return CachedHealthSample(kind: .run, start: start, end: start.addingTimeInterval(45 * 60), distanceMeters: distance,
                                  averageHeartRate: heartRate, durationMinutes: 45, healthKitUUID: uuid, sourceBundleID: bundle,
                                  fetchedAt: start)
    }

    private func imported() async throws -> [String] {
        try await workouts.sessions(from: .distantPast, to: .distantFuture).sorted { $0.startedAt < $1.startedAt }
            .compactMap(\.healthKitUUID)
    }

    @Test func aRunWrittenByTwoAppsBecomesOneSession() async throws {
        await source.set(runs: [run("garmin", at: "2026-11-17T07:30", bundle: "com.garmin.connect.mobile"),
                                run("strava", at: "2026-11-17T07:30", bundle: "com.strava.stravaride", heartRate: 150, distance: 8_200),
                                run("other-day", at: "2026-11-18T07:30", bundle: "com.garmin.connect.mobile")])
        await history.refresh(now: now)
        #expect(try await imported() == ["strava", "other-day"])
    }

    /// The two sessions imported before the fix: the poorer one goes, unless it carries a note or an RPE entered by the user.
    @Test func anAlreadyImportedDuplicateIsRemovedUnlessItCarriesUserData() async throws {
        let start = TestClock.date("2026-11-17T07:30")
        func session(_ uuid: String, note: String? = nil) -> WorkoutSession {
            WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(45 * 60), kind: .run, source: .appleHealth,
                           status: .completed, title: "Course", note: note, healthKitUUID: uuid, createdAt: start, updatedAt: start)
        }
        try await workouts.save(session("garmin"))
        try await workouts.save(session("strava"))
        let samples = [run("garmin", at: "2026-11-17T07:30", bundle: "com.garmin.connect.mobile"),
                       run("strava", at: "2026-11-17T07:30", bundle: "com.strava.stravaride", heartRate: 150, distance: 8_200)]
        await source.set(runs: samples)

        #expect(await history.refresh(now: now))
        #expect(try await imported() == ["strava"])

        try await workouts.save(session("garmin", note: "Jambes lourdes"))
        await source.set(alwaysFullRead: true)
        await history.refresh(now: now)
        #expect(try await imported() == ["garmin"], "The annotated session stays, its duplicate without input goes")
    }
}
