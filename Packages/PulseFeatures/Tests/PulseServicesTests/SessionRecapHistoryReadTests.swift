import Foundation
import PulseContent
import PulseDomain
@testable import PulseServices
import Testing

/// Le récap ne charge plus tout l'historique (#214) : les séances des exercices de la séance pour les records et les plateaus,
/// la fenêtre de 28 jours et le début de l'historique pour le ratio. Il rend exactement le bilan calculé sur tout l'historique.
struct SessionRecapHistoryReadTests {
    private typealias Fix = FinishFixtures
    private static let squat = ExerciseReference.content(id: "back-squat-barbell")

    private let clock = MutableClock("2026-11-02T08:00")
    private let memory = InMemoryWorkoutRepository()
    private let reads: ReadCountingWorkoutRepository
    private let store = InMemoryActiveSessionStore()
    private let profiles = InMemoryProfileRepository()
    private let userExercises = InMemoryUserExerciseRepository()

    init() {
        reads = ReadCountingWorkoutRepository(inner: memory)
    }

    private func service() -> ActiveSessionService {
        let clock = clock
        let records = RecordsService(workouts: reads, records: InMemoryPersonalRecordRepository(), userExercises: userExercises,
                                     library: .bundled, now: { clock.now })
        return ActiveSessionService(store: store, workouts: reads, profiles: profiles, settings: InMemoryExerciseSettingsRepository(),
                                    userExercises: userExercises, records: records, library: .bundled,
                                    restNotifier: StubRestTimerNotifier(), activity: StubSessionActivityController(),
                                    calendar: TestClock.calendar, now: { clock.now })
    }

    private func resume(_ session: LiveSession) async throws -> ActiveSessionService {
        try await store.save(ActiveSessionSnapshot(id: session.id, startedAt: session.startedAt, updatedAt: session.lastActionAt,
                                                   payload: try session.encoded()))
        return service()
    }

    private func seed(_ start: String, _ sets: [WorkoutSet], kind: SessionKind = .strength, source: SessionSource = .pulse,
                      status: SessionStatus = .completed, rpe: Double? = 7, minutes: Double? = 60) async throws {
        let ordered = sets.enumerated().map { index, set in
            var set = set
            set.order = index
            return set
        }
        let day = TestClock.date(start)
        try await memory.save(WorkoutSession(startedAt: day, kind: kind, source: source, status: status, title: "Séance",
                                             overallRPE: rpe, durationMinutes: minutes, sets: ordered, createdAt: day, updatedAt: day))
    }

    /// Dix semaines d'historique : un bench qui stagne à 70 × 5 (un plateau), un pec deck, du squat que la séance ne fait pas,
    /// une course, une sortie importée d'Apple Santé, une séance Hevy ancienne et une séance d'après la séance passée.
    private func seedHistory() async throws {
        try await seed("2026-06-01T08:00", [LiveFixtures.done(LiveFixtures.bench, 50, 8)], source: .hevy)
        try await seed("2026-05-20T08:00", [], kind: .ride, source: .appleHealth)
        for (index, day) in ["2026-09-07", "2026-09-14", "2026-09-21", "2026-09-28", "2026-10-05", "2026-10-12", "2026-10-19",
                             "2026-10-26"].enumerated() {
            try await seed("\(day)T08:00", [LiveFixtures.done(LiveFixtures.bench, 70, 5), LiveFixtures.done(LiveFixtures.bench, 60, 12),
                                            LiveFixtures.done(LiveFixtures.pecDeck, 40 + Double(index), 10)])
            try await seed("\(day)T18:00", [LiveFixtures.done(Self.squat, 100 + Double(index) * 2.5, 5)])
        }
        try await seed("2026-10-28T07:00", [], kind: .run, rpe: 6, minutes: 45)
        try await seed("2026-10-30T07:00", [LiveFixtures.done(LiveFixtures.pullUp, nil, 8)], status: .abandoned)
        try await seed("2026-11-20T08:00", [LiveFixtures.done(LiveFixtures.bench, 90, 5)])
    }

    /// Le bilan d'avant #214 : tout l'historique lu avec ses séries, puis le même calcul.
    private func recapOnTheWholeHistory(_ session: LiveSession, endedAt: Date) async throws -> SessionRecap {
        let draft = session.workoutSession(status: .completed, endedAt: endedAt, overallRPE: nil, note: nil, savedAt: clock.now)
        let history = try await memory.sessions(from: .distantPast, to: session.historyLimit).filter { $0.id != session.id }
        let directory = ExerciseDirectory(library: .bundled, userExercises: try await userExercises.all(includeArchived: true))
        let loadKinds = Dictionary(session.exercises.map { ($0.exercise, $0.loadKind) }, uniquingKeysWith: { first, _ in first })
        let profile = try await profiles.load()
        let load = LoadHistory(sessions: history, onboardingCompletedAt: profile?.onboardingCompletedAt, endedAt: endedAt,
                               calendar: TestClock.calendar)
        return SessionRecap.make(draft: draft, history: history, directory: directory,
                                 loadKind: { loadKinds[$0] ?? directory.loadKind(of: $0) }, load: load, profile: profile)
    }

    private func expectTheSameRecap(_ session: LiveSession, endedAt: Date) async throws -> SessionRecap {
        let service = try await resume(session)
        await reads.reset()
        let recap = try await service.recap(endedAt: endedAt)
        #expect(await reads.readTheWholeHistory == false)
        let expected = try await recapOnTheWholeHistory(session, endedAt: endedAt)
        #expect(recap == expected)
        for rpe in [5, 7, 9] { #expect(recap.loadSentence(rpe: rpe) == expected.loadSentence(rpe: rpe)) }
        return recap
    }

    @Test func theRecapOfALiveSessionIsTheOneOfTheWholeHistory() async throws {
        try await seedHistory()
        try await profiles.save(UserProfile(onboardingCompletedAt: TestClock.date("2026-09-01T08:00"), createdAt: .t0, updatedAt: .t0))
        clock.set("2026-11-21T08:00")
        // 92,5 × 5 bat le record de charge ; le pec deck égale, les tractions font deux répétitions de plus.
        let session = LiveSession(title: "Push", startedAt: clock.now, lastActionAt: clock.now, exercises: [
            Fix.bench([Fix.set(92.5, 5, at: "2026-11-21T08:10")]),
            Fix.pecDeck([Fix.set(47, 10, at: "2026-11-21T08:20")]),
            Fix.pullUp([Fix.set(nil, 10, at: "2026-11-21T08:30")])
        ])
        let recap = try await expectTheSameRecap(session, endedAt: clock.now.addingTimeInterval(3_600))
        #expect(recap.beatenRecords.count == 3)
        #expect(recap.loadSentence(rpe: 7).contains("Ratio"))
        #expect(await reads.exerciseReads == [[LiveFixtures.bench, LiveFixtures.pecDeck, LiveFixtures.pullUp]])
    }

    @Test func aPlateauIsStillConfirmedOnTheSessionsOfTheExercise() async throws {
        try await seedHistory()
        try await memory.delete(id: try #require(try await memory.sessions(from: TestClock.date("2026-11-20T00:00"),
                                                                           to: .distantFuture).first).id)
        let session = Fix.session([Fix.bench([Fix.set(70, 5, at: "2026-11-02T08:10")])])
        let recap = try await expectTheSameRecap(session, endedAt: clock.now.addingTimeInterval(3_000))
        #expect(recap.plateaus.count == 1 && recap.beatenRecords.isEmpty)
    }

    @Test func aSessionAlreadyWrittenDoesNotCountForItself() async throws {
        // Aucun autre historique : la séance déjà écrite par un `finish` interrompu n'est ni son propre record ni le début de
        // l'historique.
        let session = Fix.session([Fix.bench(Fix.benchSets())])
        try await memory.save(session.workoutSession(status: .completed, endedAt: clock.now, overallRPE: 7, note: nil,
                                                     savedAt: clock.now))
        let recap = try await expectTheSameRecap(session, endedAt: clock.now.addingTimeInterval(3_300))
        #expect(recap.beatenRecords.isEmpty)
        try await seed("2026-08-01T08:00", [LiveFixtures.done(LiveFixtures.bench, 60, 5)])
        #expect(try await expectTheSameRecap(session, endedAt: clock.now.addingTimeInterval(3_300)).beatenRecords.isEmpty == false)
    }

    @Test func aPastSessionOnlySeesWhatComesBeforeIt() async throws {
        try await seedHistory()
        // Saisie après coup pour le 15 octobre : la séance du 20 novembre (90 kg) et celles d'après ne comptent pas.
        let start = TestClock.date("2026-10-15T08:00")
        let session = LiveSession(title: "Push", startedAt: start, lastActionAt: start, exercises: [
            Fix.bench([Fix.set(72.5, 5, at: "2026-10-15T08:10")])
        ], pastEndedAt: start.addingTimeInterval(3_600))
        let recap = try await expectTheSameRecap(session, endedAt: start.addingTimeInterval(3_600))
        #expect(recap.beatenRecords.map(\.kind).contains(.maxWeight))
        // Sans rien avant elle, le début de l'historique n'est pas une séance d'après.
        let first = LiveSession(title: "Push", startedAt: TestClock.date("2026-01-05T08:00"),
                                lastActionAt: TestClock.date("2026-01-05T08:00"),
                                exercises: [Fix.bench([Fix.set(40, 5, at: "2026-01-05T08:10")])],
                                pastEndedAt: TestClock.date("2026-01-05T09:00"))
        _ = try await expectTheSameRecap(first, endedAt: TestClock.date("2026-01-05T09:00"))
    }

    @Test func finishingASessionNoLongerReadsTheWholeHistory() async throws {
        try await seedHistory()
        let service = try await resume(Fix.session([Fix.bench(Fix.benchSets())]))
        await reads.reset()
        let saved = try await service.finish(overallRPE: 7, note: nil, endedAt: clock.now.addingTimeInterval(3_300))
        #expect(await reads.readTheWholeHistory == false)
        #expect(await reads.exerciseReads == [[LiveFixtures.bench]])
        // 72,5 × 5 le 2 novembre bat les 70 kg d'avant ; la séance du 20 novembre garde son record de 90 kg.
        #expect(saved.sets.map(\.isPersonalRecord) == [false, false, true])
    }
}
