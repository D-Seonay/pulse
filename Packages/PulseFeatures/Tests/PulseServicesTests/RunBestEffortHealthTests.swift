import Foundation
import PulseContent
import PulseDomain
import Testing

@testable import PulseServices

@Suite("Meilleurs segments des courses Apple Santé")
struct RunBestEffortHealthTests {
    private let start = TestClock.date("2026-11-24T07:00")

    private func run(meters: Double?, minutes: Double, daysAgo: Double = 1, uuid: String? = UUID().uuidString) -> WorkoutSession {
        let date = start.addingTimeInterval(-daysAgo * 86_400)
        var session = WorkoutSession(startedAt: date, kind: .run, source: .appleHealth, status: .completed, title: "Course",
                                     durationMinutes: minutes, distanceMeters: meters, createdAt: date, updatedAt: date)
        session.healthKitUUID = uuid
        return session
    }

    /// Les échantillons de distance d'une sortie, un toutes les 10 s : `legs` donne la distance et la vitesse de chaque morceau.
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

    @Test("le passage calcule les courses d'Apple Santé depuis leurs échantillons, sinon leur tracé, une seule fois")
    func refreshReadsHealthRuns() async throws {
        let workouts = InMemoryWorkoutRepository()
        let store = InMemoryRunBestEffortStore()
        // 12 km : 3 km à 2,5 m/s, 5 km à 4 m/s, 4 km à 2,5 m/s. L'allure moyenne donnerait 5 km en 30:25, le segment en 20:50.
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
        // Le tracé, raccourci à la distance de la séance : 5 km à 3 m/s.
        let routedFiveK = try #require(cached[routed.id]?.seconds(for: 5_000))
        #expect(abs(routedFiveK - 5_000.0 / 3) < 25)
        // Sans échantillons ni tracé, ou disparue d'Apple Santé : retenue, les records restent à l'allure moyenne.
        #expect(cached[bare.id]?.efforts == [] && cached[gone.id]?.efforts == [])
        // Une lecture en échec est retentée ; trop courte ou sans identifiant, rien n'est lu.
        #expect(cached[failing.id] == nil && cached[short.id] == nil && cached[unknown.id] == nil)
        #expect(await health.reads.contains(failing.healthKitUUID ?? ""))
        #expect(await health.reads.contains(short.healthKitUUID ?? "") == false)

        // Un second passage ne relit que la course en échec.
        await health.resetReads()
        #expect(await index.refresh(now: start) == 0)
        #expect(await health.reads == [failing.healthKitUUID ?? ""])

        // Les Stats prennent le segment, plus rapide que l'allure moyenne.
        let directory = ExerciseDirectory(
            library: ContentLibrary(catalog: ExerciseCatalog(schemaVersion: 1, contentVersion: "test", exercises: []), templates: []),
            userExercises: [])
        let stats = RecordStats.make(records: [], sessions: [long], directory: directory, period: .month, now: start,
                                     calendar: TestClock.calendar, runEfforts: cached)
        #expect(stats.runs.first?.isSegment == true)
        #expect(abs((stats.runs.first?.seconds ?? 0) - 1_250) < 1e-3)
    }

    @Test("un seul échantillon sur toute la sortie ne fait pas un segment : le tracé est pris, sinon l'allure moyenne reste")
    func singleDistanceSampleIsNotASegment() throws {
        let session = run(meters: 6_000, minutes: 30)
        let whole = [RunDistanceSample(start: session.startedAt, end: session.startedAt.addingTimeInterval(1_800), meters: 6_000)]
        #expect(RunBestEffortIndex.efforts(of: HealthRunPath(distances: whole), session: session).efforts == [])
        // 2 km à 2,5 m/s puis 4 km à 4 m/s : le tracé donne un 5 km plus rapide que l'allure moyenne.
        let route = RunTraceFactory.legs([(2_000, 2.5), (4_000, 4)], start: session.startedAt)
        let efforts = RunBestEffortIndex.efforts(of: HealthRunPath(distances: whole, route: route), session: session)
        let fiveK = try #require(efforts.seconds(for: 5_000))
        #expect(abs(fiveK - (1_000 / 2.5 + 4_000 / 4)) < 25)
    }

    @Test("un premier passage sur beaucoup de courses se répartit sur les suivants, des plus récentes aux plus anciennes")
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

    @Test("sans source Apple Santé, les courses importées ne sont pas lues et leur entrée est oubliée")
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

/// Une source de parcours en mémoire : un identifiant absent de `paths` n'est plus dans Apple Santé, un de `failing` échoue.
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
