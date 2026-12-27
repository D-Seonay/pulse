import Foundation
import PulseContent
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

@Suite("Shared program links: from a link to a program")
struct ProgramLinkReaderTests {
    private let now = TestClock.date("2026-11-02T08:00")
    private let later = TestClock.date("2026-12-27T10:00")
    private let reader = ProgramLinkReader(library: .bundled)

    private func received(fragment: String) throws -> ReceivedProgram {
        guard case .program(let received) = reader.read(fragment: fragment, now: later) else {
            throw SharedProgramSamples.NotAProgram()
        }
        return received
    }

    private func received(fixture name: String) throws -> ReceivedProgram {
        try received(fragment: try SharedProgramSamples.fixture(named: name))
    }

    private func contentIDs(_ day: RoutineDay) -> [String?] {
        day.exercises.map(\.exercise.contentID)
    }

    // MARK: - A program comes back as it left

    @Test("each bundled program comes back from its link as it left", arguments: SharedProgramSamples.templateIDs)
    func eachBundledProgramComesBack(templateID: String) throws {
        let program = try SharedProgramSamples.template(templateID, now: now)
        let received = try received(fragment: try SharedProgramSamples.fragment(of: program, userExercises: []))
        #expect(ProgramShape(received.program, userExercises: [])
            == ProgramShape(program, userExercises: []))
        #expect(received.customExercises.isEmpty)
        #expect(received.droppedExercises == 0)
        #expect(received.droppedDays == 0)
    }

    @Test("a program with custom exercises, a superset, ranges per set and runs comes back as it left")
    func theHomeProgramComesBack() throws {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let fragment = try SharedProgramSamples.fragment(of: sample.program, userExercises: sample.userExercises)
        let received = try received(fragment: fragment)
        #expect(ProgramShape(received.program, userExercises: received.customExercises)
            == ProgramShape(sample.program, userExercises: sample.userExercises))
        #expect(received.customExercises.map(\.name) == ["Gainage sur ballon", "Tirage maison"])
        #expect(received.droppedExercises == 0)
        #expect(received.droppedDays == 0)
    }

    @Test("the received program is a new one: its own identifiers, no template, no block, not archived, dated now")
    func theReceivedProgramIsNew() throws {
        var program = try SharedProgramSamples.template("upper-lower", now: now)
        program.block = TrainingBlock(weeks: 6, startDayKey: "2026-11-02")
        program.isArchived = true
        let received = try received(fragment: try SharedProgramSamples.fragment(of: program, userExercises: [])).program
        #expect(received.id != program.id)
        #expect(Set(received.days.map(\.id)).isDisjoint(with: program.days.map(\.id)))
        #expect(Set(received.days.map(\.id)).count == 4)
        let exerciseIDs = received.days.flatMap { $0.exercises.map(\.id) }
        #expect(Set(exerciseIDs).count == 24)
        #expect(Set(exerciseIDs).isDisjoint(with: program.days.flatMap { $0.exercises.map(\.id) }))
        #expect(received.templateID == nil)
        #expect(received.block == nil)
        #expect(!received.isArchived)
        #expect(received.createdAt == later)
        #expect(received.updatedAt == later)
        #expect(received.sessionsPerWeek == 4)
        #expect(received.weekLayout.count == 7)
    }

    @Test("the custom exercises of the sender get their own identifiers, are not archived and are dated now")
    func theCustomExercisesAreNew() throws {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let fragment = try SharedProgramSamples.fragment(of: sample.program, userExercises: sample.userExercises)
        let received = try received(fragment: fragment)
        #expect(Set(received.customExercises.map(\.id)).isDisjoint(with: sample.userExercises.map(\.id)))
        #expect(received.customExercises.map(\.isArchived) == [false, false])
        #expect(received.customExercises.map(\.createdAt) == [later, later])
        #expect(received.customExercises.map(\.updatedAt) == [later, later])
        let used = Set(received.program.days.flatMap { $0.exercises.compactMap(\.exercise.userID) })
        #expect(used == Set(received.customExercises.map(\.id)))
    }

    @Test("reading the same link twice gives two programs that share no identifier")
    func twoReadingsShareNoIdentifier() throws {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let fragment = try SharedProgramSamples.fragment(of: sample.program, userExercises: sample.userExercises)
        let first = try received(fragment: fragment)
        let second = try received(fragment: fragment)
        #expect(first.program.id != second.program.id)
        #expect(Set(first.customExercises.map(\.id)).isDisjoint(with: second.customExercises.map(\.id)))
        #expect(ProgramShape(first.program, userExercises: first.customExercises)
            == ProgramShape(second.program, userExercises: second.customExercises))
    }

    // MARK: - The three outcomes

    @Test("a link from a later version, a damaged link and a link with no day left are told apart")
    func theThreeOutcomes() throws {
        #expect(reader.read(fragment: "v2.x", now: later) == .newer)
        #expect(reader.read(fragment: "", now: later) == .unreadable)
        #expect(reader.read(fragment: "v1.abc", now: later) == .unreadable)
        let onlyAnUnknownRun = SharedProgram(name: "Tempo", week: [0, nil, nil, nil, nil, nil, nil],
                                             days: [SharedProgramDay(name: "Tempo", content: .run(SharedProgramRun(type: "tempo")))])
        #expect(reader.receive(onlyAnUnknownRun, now: later) == nil)
        let fragment = try #require(SharedProgramLink.fragment(for: onlyAnUnknownRun))
        #expect(reader.read(fragment: fragment, now: later) == .unreadable)
    }

    // MARK: - The fixtures the site only displays

    @Test("a row that points outside the custom exercises is dropped and counted, its neighbor stays")
    func aRowOutsideTheCustomExercises() throws {
        let received = try received(fixture: "A row that points outside the custom exercises, next to a known exercise")
        #expect(received.droppedExercises == 1)
        #expect(received.program.days.map(contentIDs) == [["back-squat-barbell"]])
        #expect(received.customExercises.isEmpty)
    }

    @Test("a row that uses a custom exercise without a name is dropped and counted, and nothing is created")
    func aCustomExerciseWithoutAName() throws {
        let received = try received(fixture: "A custom exercise without a name, next to a known exercise")
        #expect(received.droppedExercises == 1)
        #expect(received.program.days.map(contentIDs) == [["back-squat-barbell"]])
        #expect(received.customExercises.isEmpty)
    }

    @Test("an exercise this version does not know is dropped and counted")
    func anExerciseThisVersionDoesNotKnow() throws {
        let received = try received(fixture: "A catalog identifier this version does not know, next to a known exercise")
        #expect(received.droppedExercises == 1)
        #expect(received.droppedDays == 0)
        #expect(received.program.days.map(contentIDs) == [["back-squat-barbell"]])
    }

    @Test("a run of a type this version does not know is dropped and counted, and its weekday becomes a rest day")
    func aRunTypeThisVersionDoesNotKnow() throws {
        let received = try received(fixture: "A run type this version does not know, next to a strength day")
        #expect(received.droppedDays == 1)
        #expect(received.droppedExercises == 0)
        #expect(received.program.days.map(\.name) == ["Force"])
        #expect(received.program.weekLayout == [received.program.days[0].id, nil, nil, nil, nil, nil, nil])
        #expect(received.program.sessionsPerWeek == 1)
    }

    @Test("numbers outside the bounds of the editor come back inside them")
    func numbersOutsideTheBounds() throws {
        let received = try received(fixture: "Numbers outside the bounds of the editor")
        let exercises = try #require(received.program.days.first?.exercises)
        #expect(exercises.map(\.sets) == [10, 1])
        #expect(exercises.map(\.repsMin) == [2, 5])
        #expect(exercises.map(\.repsMax) == [30, 5_400])
        #expect(exercises.map(\.targetRPE) == [10, 6])
        #expect(exercises.map(\.restSeconds) == [300, 0])
        #expect(RoutineRules.issues(in: exercises[0], tracksDuration: false).isEmpty)
        #expect(RoutineRules.issues(in: exercises[1], tracksDuration: true).isEmpty)
    }

    @Test("every program of the fixtures comes out with numbers the editor allows")
    func everyFixtureProgramIsWithinTheBounds() throws {
        let directory = ExerciseDirectory(library: .bundled, userExercises: [])
        var programs = 0
        for fixture in try SharedProgramSamples.fixtures() where fixture.outcome == "program" {
            guard case .program(let received) = reader.read(fragment: fixture.fragment, now: later) else {
                Issue.record("\(fixture.name): not a program")
                continue
            }
            programs += 1
            let custom = Dictionary(received.customExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for day in received.program.days {
                #expect(day.exercises.map(\.order) == Array(day.exercises.indices), "\(fixture.name)")
                for exercise in day.exercises {
                    let timed = exercise.exercise.userID.flatMap { custom[$0]?.tracksDuration }
                        ?? directory.info(exercise.exercise)?.tracksDuration
                    let tracksDuration = try #require(timed as Bool?, "\(fixture.name): an exercise nobody knows")
                    #expect(RoutineRules.issues(in: exercise, tracksDuration: tracksDuration).isEmpty, "\(fixture.name)")
                }
            }
            #expect(received.program.weekLayout.count == 7, "\(fixture.name)")
            #expect(received.program.sessionsPerWeek == received.program.weekLayout.compactMap { $0 }.count, "\(fixture.name)")
        }
        #expect(programs == 28)
    }

    @Test("every limit at its value is taken: 20 days, 30 exercises a day, 40 custom exercises, 10 ranges per set")
    func everyLimitAtItsValue() throws {
        let name = "Every limit at its value: 20 days, 30 exercises a day, 40 custom exercises, 10 ranges per set"
        let received = try received(fixture: name)
        #expect(received.program.days.count == 20)
        #expect(received.program.days.map(\.exercises.count).reduce(0, +) + received.droppedExercises == 600)
    }

    // MARK: - Names

    @Test("a program and a day without a name get one, in the language of the app")
    func defaultNames() throws {
        let nameless = SharedProgram(name: "", week: [0, 1, nil, nil, nil, nil, nil], days: [
            SharedProgramDay(name: "", content: .strength([])),
            SharedProgramDay(name: " ", content: .run(SharedProgramRun(type: "easy", minutes: 30)))
        ])
        let french = try #require(reader.receive(nameless, now: later))
        #expect(french.program.name == "Programme reçu")
        #expect(french.program.days.map(\.name) == ["Séance", "Séance"])
        let english = try AppLanguage.inEnglish { try #require(reader.receive(nameless, now: later)) }
        #expect(english.program.name == "Received program")
        #expect(english.program.days.map(\.name) == ["Workout", "Workout"])
    }

    @Test("names the sender gave are kept as they are, in any language of the app")
    func theNamesOfTheSenderAreKept() throws {
        let program = try SharedProgramSamples.template("upper-lower", now: now)
        let fragment = try SharedProgramSamples.fragment(of: program, userExercises: [])
        let english = try AppLanguage.inEnglish { try received(fragment: fragment) }
        #expect(english.program.name == "Haut / Bas")
        #expect(english.program.days.map(\.name) == ["Haut A", "Bas A", "Haut B", "Bas B"])
    }
}
