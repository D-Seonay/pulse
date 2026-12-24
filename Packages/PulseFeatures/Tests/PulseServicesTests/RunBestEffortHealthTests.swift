import Foundation
import PulseContent
import PulseDomain
import Testing

@testable import PulseServices

@Suite("Best segments of Apple Health runs")
struct RunBestEffortHealthTests {
    private let start = TestClock.date("2026-11-24T07:00")

    private func run(meters: Double?, minutes: Double, daysAgo: Double = 1, uuid: String? = UUID().uuidString) -> WorkoutSession {
        let date = start.addingTimeInterval(-daysAgo * 86_400)
        var session = WorkoutSession(startedAt: date, kind: .run, source: .appleHealth, status: .completed, title: "Course",
                                     durationMinutes: minutes, distanceMeters: meters, createdAt: date, updatedAt: date)
        session.healthKitUUID = uuid
        return session
    }

    /// The distance samples of a run, one every 10 s: `legs` gives the distance and speed of each piece.
    private func distances(_ legs: [(meters: Double, speed: Double)], start: Date) -> [RunDistanceSample] {
        var samples: [RunDistanceSample] = []
        var time = start
        for leg in legs {
            for _ in 0..<Int(leg.meters / (leg.speed * 10)) {
                samples.append(RunDistanceSample(start: time, end: time.addingTimeInterval(10), meters: leg.speed * 10))
                time = time.addingTimeInterval(10)
            }
        }
        return samples
    }

    @Test("the pass computes Apple Health runs from their samples, otherwise their track, only once")
    func refreshReadsHealthRuns() async throws {
        let workouts = InMemoryWorkoutRepository()
        let store = InMemoryRunBestEffortStore()
        // 12 km: 3 km at 2.5 m/s, 5 km at 4 m/s, 4 km at 2.5 m/s. The average pace would give 5 km in 30:25, the segment in 20:50.
        let long = run(meters: 12_000, minutes: 73)
        let routed = run(meters: 6_000, minutes: 30)
        let bare = run(meters: 8_000, minutes: 40)
        let gone = run(meters: 7_000, minutes: 35)
        let failing = run(meters: 7_000, minutes: 35)
        let short = run(meters: 4_000, minutes: 20)
        let unknown = run(meters: 7_000, minutes: 35, uuid: nil)
        for session in [long, routed, bare, gone, failing, short, unknown] { try await workouts.save(session) }
        let health = StubRunPathSource(paths: [
            long.healthKitUUID: HealthRunPath(distances: distances([(3_000, 2.5), (5_000, 4), (4_000, 2.5)], start: long.startedAt)),
            routed.healthKitUUID: HealthRunPath(route: RunTraceFactory.legs([(6_000, 3)], start: routed.startedAt)),
            bare.healthKitUUID: HealthRunPath()
        ], failing: [failing.healthKitUUID ?? ""])

        let index = RunBestEffortIndex(workouts: workouts, tracks: InMemoryRunTrackRepository(), store: store, health: health)
        #expect(await index.refresh(now: start) == 4)
        let cached = await store.all()
        let fiveK = try #require(cached[long.id]?.seconds(for: 5_000))
        #expect(abs(fiveK - 1_250) < 1e-3)
        #expect(cached[long.id]?.seconds(for: 10_000) != nil)
        #expect(cached[long.id]?.seconds(for: RunDistance.half.rawValue) == nil)
        // The route, shortened to the session distance: 5 km at 3 m/s.
        let routedFiveK = try #require(cached[routed.id]?.seconds(for: 5_000))
        #expect(abs(routedFiveK - 5_000.0 / 3) < 25)
        // With no samples and no route, or gone from Apple Health: held back, the records stay at the average pace.
        #expect(cached[bare.id]?.efforts == [] && cached[gone.id]?.efforts == [])
        // A failed read is retried; too short or with no identifier, nothing is read.
        #expect(cached[failing.id] == nil && cached[short.id] == nil && cached[unknown.id] == nil)
        #expect(await health.reads.contains(failing.healthKitUUID ?? ""))
        #expect(await health.reads.contains(short.healthKitUUID ?? "") == false)

        // A second run only rereads the failed run.
        await health.resetReads()
        #expect(await index.refresh(now: start) == 0)
        #expect(await health.reads == [failing.healthKitUUID ?? ""])

        // Stats take the segment, faster than the average pace.
        let directory = ExerciseDirectory(
            library: ContentLibrary(catalog: ExerciseCatalog(schemaVersion: 1, contentVersion: "test", exercises: []), templates: []),
            userExercises: [])
        let stats = RecordStats.make(records: [], sessions: [long], directory: directory, period: .month, now: start,
                                     calendar: TestClock.calendar, runEfforts: cached)
        #expect(stats.runs.first?.isSegment == true)
        #expect(abs((stats.runs.first?.seconds ?? 0) - 1_250) < 1e-3)
    }

    @Test("a single sample over the whole outing does not make a segment: the track is used, otherwise the average pace stays")
    func singleDistanceSampleIsNotASegment() throws {
        let session = run(meters: 6_000, minutes: 30)
        let whole = [RunDistanceSample(start: session.startedAt, end: session.startedAt.addingTimeInterval(1_800), meters: 6_000)]
        #expect(RunBestEffortIndex.efforts(of: HealthRunPath(distances: whole), session: session).efforts == [])
        // 2 km at 2.5 m/s then 4 km at 4 m/s: the route gives a 5 km faster than the average pace.
        let route = RunTraceFactory.legs([(2_000, 2.5), (4_000, 4)], start: session.startedAt)
        let efforts = RunBestEffortIndex.efforts(of: HealthRunPath(distances: whole, route: route), session: session)
        let fiveK = try #require(efforts.seconds(for: 5_000))
        #expect(abs(fiveK - (1_000 / 2.5 + 4_000 / 4)) < 25)
    }

    @Test("a first pass over many runs is spread over the next ones, from the most recent to the oldest")
    func healthReadsAreCappedPerPass() async throws {
        let workouts = InMemoryWorkoutRepository()
        let store = InMemoryRunBestEffortStore()
        let runs = (0...RunBestEffortIndex.healthRunsPerPass).map { run(meters: 6_000, minutes: 30, daysAgo: Double($0 + 1)) }
        for session in runs { try await workouts.save(session) }
        let index = RunBestEffortIndex(workouts: workouts, tracks: InMemoryRunTrackRepository(), store: store,
                                       health: StubRunPathSource(paths: [:]))

        #expect(await index.refresh(now: start) == RunBestEffortIndex.healthRunsPerPass)
        let oldest = try #require(runs.last)
        #expect(await store.all()[oldest.id] == nil)
        #expect(await index.refresh(now: start) == 1)
        #expect(await store.all()[oldest.id] != nil)
    }

    @Test("without an Apple Health source, imported runs are not read and their entry is forgotten")
    func withoutHealthSourceImportedRunsAreSkipped() async throws {
        let workouts = InMemoryWorkoutRepository()
        let session = run(meters: 6_000, minutes: 30)
        try await workouts.save(session)
        let store = InMemoryRunBestEffortStore([RunBestEfforts(id: session.id, efforts: [])])
        let index = RunBestEffortIndex(workouts: workouts, tracks: InMemoryRunTrackRepository(), store: store)
        #expect(await index.refresh(now: start) == 0)
        #expect(await store.all().isEmpty)
    }
}

/// An in-memory route source: an identifier missing from `paths` is no longer in Apple Health, one in `failing` fails.
private actor StubRunPathSource: HealthRunPathSource {
    struct ReadFailure: Error {}

    private let paths: [String: HealthRunPath]
    private let failing: Set<String>
    private(set) var reads: [String] = []

    init(paths: [String?: HealthRunPath], failing: Set<String> = []) {
        self.paths = Dictionary(paths.compactMap { key, value in key.map { ($0, value) } }, uniquingKeysWith: { first, _ in first })
        self.failing = failing
    }

    func runPath(healthKitUUID: String) async throws -> HealthRunPath? {
        reads.append(healthKitUUID)
        if failing.contains(healthKitUUID) { throw ReadFailure() }
        return paths[healthKitUUID]
    }

    func resetReads() {
        reads = []
    }
}
