import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// The recompute limited to the exercises of a session being added (#214) gives exactly the records and marks of the full
/// recompute: two twin histories receive the same sessions, one recomputes everything, the other only the session's exercises.
struct RecordsScopedRecomputeTests {
    private static let now = TestClock.date("2026-12-01T09:00")
    private static let bench = ExerciseReference.content(id: "bench-press-barbell")
    private static let squat = ExerciseReference.content(id: "back-squat-barbell")
    private static let pullUp = ExerciseReference.content(id: "pull-up")
    private static let pecDeck = ExerciseReference.content(id: "pec-deck-machine")

    /// A history, its records and its service.
    private struct World {
        let reads = ReadCountingWorkoutRepository()
        let records = InMemoryPersonalRecordRepository()
        let service: RecordsService

        init() {
            service = RecordsService(workouts: reads, records: records, userExercises: InMemoryUserExerciseRepository(),
                                     library: .bundled, now: { RecordsScopedRecomputeTests.now })
        }

        /// The records without their identifier, drawn at random at each computation.
        func recordLines() async throws -> [String] {
            try await records.records(for: nil).map { record in
                "\(record.exercise)|\(record.kind)|\(record.value)|\(record.weightKg ?? -1)|\(record.date.timeIntervalSince1970)|"
                    + "\(record.sessionID?.uuidString ?? "")|\(record.setID?.uuidString ?? "")|\(record.exerciseName)"
            }.sorted()
        }
    }

    private let full = World()
    private let scoped = World()

    private static func set(_ exercise: ExerciseReference, _ weightKg: Double?, _ reps: Int, type: SetType = .working) -> WorkoutSet {
        WorkoutSet(order: 0, exercise: exercise, exerciseName: "\(exercise)", setType: type, actualWeightKg: weightKg,
                   actualReps: reps)
    }

    private static func session(_ start: String, _ sets: [WorkoutSet], source: SessionSource = .pulse,
                                status: SessionStatus = .completed) -> WorkoutSession {
        let ordered = sets.enumerated().map { index, set in
            var set = set
            set.order = index
            return set
        }
        return WorkoutSession(startedAt: TestClock.date(start), kind: .strength, source: source, status: status, title: "Séance",
                              sets: ordered, createdAt: .t0, updatedAt: .t0)
    }

    /// A session being added: full recompute on one side, recompute of its exercises on the other.
    private func finish(_ session: WorkoutSession) async throws {
        try await full.reads.save(session)
        _ = try await full.service.recomputeAll()
        try await scoped.reads.save(session)
        _ = try await scoped.service.recompute(exercises: Set(session.sets.map(\.exercise)))
    }

    /// A deletion, a correction or an import: full recompute on both sides, as in the app.
    private func recomputeEverything() async throws {
        _ = try await full.service.recomputeAll()
        _ = try await scoped.service.recomputeAll()
    }

    private func expectTheSameRecords(_ comment: Comment? = nil) async throws {
        #expect(try await scoped.recordLines() == full.recordLines(), comment)
        let fullSessions = try await full.reads.sessions(from: .distantPast, to: .distantFuture)
        #expect(try await scoped.reads.sessions(from: .distantPast, to: .distantFuture) == fullSessions, comment)
    }

    @Test func theFirstRecordOfAnExerciseIsFounded() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5), Self.set(Self.squat, 100, 5)]))
        try await expectTheSameRecords()
        // Max load and estimated 1RM of each exercise; a first pass marks no set.
        #expect(try await scoped.records.records(for: nil).count == 4)
        #expect(try await scoped.reads.sessions(from: .distantPast, to: .distantFuture).flatMap(\.sets).allSatisfy { !$0.isPersonalRecord })
        // The squat comes next alone: the bench records do not move.
        try await finish(Self.session("2026-11-04T08:00", [Self.set(Self.squat, 105, 5)]))
        try await expectTheSameRecords()
        #expect(try await scoped.records.records(for: Self.bench).count == 2)
    }

    @Test func anEqualledRecordIsNotBeaten() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5)]))
        let equal = Self.session("2026-11-04T08:00", [Self.set(Self.bench, 60, 5)])
        try await finish(equal)
        try await expectTheSameRecords()
        #expect(try await scoped.reads.session(id: equal.id)?.sets.map(\.isPersonalRecord) == [false])
        #expect(try await scoped.records.records(for: nil).count == 2)
    }

    @Test func aBeatenRecordThenADeletedSessionFallsBack() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5)]))
        let record = Self.session("2026-11-04T08:00", [Self.set(Self.bench, 70, 5)])
        try await finish(record)
        try await expectTheSameRecords()
        #expect(try await scoped.reads.session(id: record.id)?.sets.map(\.isPersonalRecord) == [true])

        try await full.reads.delete(id: record.id)
        try await scoped.reads.delete(id: record.id)
        try await recomputeEverything()
        try await expectTheSameRecords()
        // 65 kg beats the record again, back to 60 kg.
        let next = Self.session("2026-11-06T08:00", [Self.set(Self.bench, 65, 5)])
        try await finish(next)
        try await expectTheSameRecords()
        #expect(try await scoped.reads.session(id: next.id)?.sets.map(\.isPersonalRecord) == [true])
    }

    @Test func aBodyweightExerciseCountsRepetitions() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.pullUp, nil, 8), Self.set(Self.pullUp, 10, 4)]))
        let more = Self.session("2026-11-04T08:00", [Self.set(Self.pullUp, 0, 10), Self.set(Self.pullUp, 10, 4),
                                                     Self.set(Self.bench, 60, 5)])
        try await finish(more)
        try await expectTheSameRecords()
        // Neither max load nor 1RM at bodyweight: the only line is « 10 répétitions au poids du corps ».
        let pullUps = try await scoped.records.records(for: Self.pullUp)
        #expect(pullUps.map(\.kind) == [.repsAtWeight] && pullUps.first?.value == 10 && pullUps.first?.weightKg == 0)
    }

    @Test func poundsStoredToTheHundredthOfAKiloAreOneLoad() async throws {
        // 150 lb typed on the keyboard (68.0389 kg) then proposed by the engine (68.04 kg): a single load (#196).
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 68.0389, 5)]))
        let again = Self.session("2026-11-04T08:00", [Self.set(Self.bench, 68.04, 6)])
        try await finish(again)
        try await expectTheSameRecords()
        let records = try await scoped.records.records(for: Self.bench).filter { $0.sessionID == again.id }
        #expect(Set(records.map(\.kind)) == [.estimatedOneRepMax, .repsAtWeight])
        #expect(records.first { $0.kind == .repsAtWeight }?.weightKg == 68.04)
    }

    @Test func anImportedSessionInThePastMovesTheRecords() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5), Self.set(Self.pecDeck, 40, 10)]))
        let later = Self.session("2026-11-10T08:00", [Self.set(Self.bench, 70, 5)])
        try await finish(later)
        // The Hevy import writes an older and heavier session, then recomputes everything.
        let imported = Self.session("2026-10-01T08:00", [Self.set(Self.bench, 80, 3), Self.set(Self.squat, 100, 5)], source: .hevy)
        try await full.reads.save(imported)
        try await scoped.reads.save(imported)
        try await recomputeEverything()
        try await expectTheSameRecords()
        #expect(try await scoped.reads.session(id: later.id)?.sets.map(\.isPersonalRecord) == [false])
        try await finish(Self.session("2026-11-12T08:00", [Self.set(Self.bench, 82.5, 3), Self.set(Self.squat, 90, 5)]))
        try await expectTheSameRecords()
    }

    @Test func aSessionEnteredAfterTheFactRewritesLaterMarks() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5)]))
        let later = Self.session("2026-11-10T08:00", [Self.set(Self.bench, 70, 5), Self.set(Self.squat, 100, 5)])
        try await finish(later)
        // A past session entered after the fact, heavier: the record of the 10th is no longer one, the squat is not touched.
        try await finish(Self.session("2026-11-05T08:00", [Self.set(Self.bench, 75, 5)]))
        try await expectTheSameRecords()
        #expect(try await scoped.reads.session(id: later.id)?.sets.map(\.isPersonalRecord) == [false, false])
        // Abandoned, it counts; in progress, it does not.
        try await finish(Self.session("2026-11-12T08:00", [Self.set(Self.bench, 77.5, 5)], status: .abandoned))
        try await finish(Self.session("2026-11-13T08:00", [Self.set(Self.bench, 90, 5)], status: .inProgress))
        try await expectTheSameRecords()
    }

    @Test func aRandomHistoryGivesTheSameRecordsAtEveryStep() async throws {
        var generator = SeededGenerator(seed: 214)
        let exercises = [Self.bench, Self.squat, Self.pullUp, Self.pecDeck, ExerciseReference.user(id: UUID())]
        let weights: [Double?] = [nil, 0, 10, 40, 60, 68.0389, 68.04, 70, 72.5, 100]
        for step in 0..<60 {
            let day = Int.random(in: 1...28, using: &generator)
            let sets = (0..<Int.random(in: 1...6, using: &generator)).map { _ in
                Self.set(exercises.randomElement(using: &generator) ?? Self.bench, weights.randomElement(using: &generator) ?? nil,
                         Int.random(in: 0...14, using: &generator), type: Bool.random(using: &generator) ? .working : .warmup)
            }
            let status: SessionStatus = step.isMultiple(of: 9) ? .abandoned : .completed
            let source: SessionSource = step.isMultiple(of: 7) ? .hevy : .pulse
            try await finish(Self.session(String(format: "2026-11-%02dT%02d:%02d", day, 6 + step % 12, step), sets, source: source,
                                          status: status))
            try await expectTheSameRecords("étape \(step)")
        }
        #expect(try await scoped.records.records(for: nil).count > 20)
    }

    @Test func aFinishedSessionNoLongerReadsTheWholeHistory() async throws {
        try await finish(Self.session("2026-11-02T08:00", [Self.set(Self.bench, 60, 5), Self.set(Self.squat, 100, 5)]))
        await scoped.reads.reset()
        let session = Self.session("2026-11-04T08:00", [Self.set(Self.bench, 62.5, 5)])
        try await scoped.reads.save(session)
        #expect(try await scoped.service.recompute(exercises: [Self.bench]) == 4)
        #expect(await scoped.reads.readTheWholeHistory == false)
        #expect(await scoped.reads.exerciseReads == [[Self.bench]])
        #expect(try await scoped.service.recompute(exercises: []) == 0)
    }
}

/// A deterministic generator (SplitMix64): the same story at each run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
