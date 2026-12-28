import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

@Suite("Shared program links: from a program to its link")
struct ProgramLinkWriterTests {
    private let now = TestClock.date("2026-11-02T08:00")

    private func fragment(of address: String) throws -> String {
        let url = try #require(URL(string: address), "« \(address) » is not an address")
        return try #require(SharedProgramAddress.fragment(of: url))
    }

    private func rows(_ day: SharedProgramDay) -> [SharedProgramExercise] {
        if case .strength(let rows) = day.content { rows } else { [] }
    }

    private func run(_ day: SharedProgramDay) -> SharedProgramRun? {
        if case .run(let run) = day.content { run } else { nil }
    }

    private func runDay(_ change: (inout RoutineDay) -> Void) -> SharedProgramRun? {
        var day = RoutineDay(order: 0, name: "Course", kind: .run, runType: .easy, runTargetMinutes: 40)
        change(&day)
        let program = Program(name: "Course", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil], days: [day],
                              createdAt: now, updatedAt: now)
        return run(ProgramLinkWriter.content(of: program, userExercises: []).days[0])
    }

    // MARK: - Content

    @Test("a bundled program is written with its days, its week and its exercises")
    func aBundledProgramIsWritten() throws {
        let content = ProgramLinkWriter.content(of: try SharedProgramSamples.template("upper-lower", now: now), userExercises: [])
        #expect(content.name == "Haut / Bas")
        #expect(content.days.count == 4)
        #expect(content.week == [0, 1, nil, 2, 3, nil, nil])
        #expect(content.exerciseCount == 24)
        #expect(content.customExercises.isEmpty)
        let first = try #require(rows(content.days[0]).first)
        #expect(first == SharedProgramExercise(reference: .catalog("chest-press-machine"), sets: 4, repsMin: 8, repsMax: 12,
                                               targetRPE: 8, restSeconds: 90))
        #expect(content.days.map(\.name) == ["Haut A", "Bas A", "Haut B", "Bas B"])
    }

    @Test("custom exercises are listed once each, in the order the program first uses them")
    func customExercisesAreListedInOrderOfFirstUse() throws {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        #expect(content.customExercises == [
            SharedCustomExercise(name: "Gainage sur ballon", primaryMuscle: .abs, secondaryMuscles: [.obliques],
                                 equipment: .bodyweight, pattern: .coreStability, region: .core, loadKind: .bodyweight,
                                 isUnilateral: true, tracksDuration: true, incrementKg: 1, restSeconds: 45),
            SharedCustomExercise(name: "Tirage maison", primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable,
                                 pattern: .verticalPull, region: .upper, isCompound: true, incrementKg: 2.5, restSeconds: 90)
        ])
        #expect(rows(content.days[0]).map(\.reference) == [.custom(0), .catalog("plank"), .custom(1), .catalog("push-up"), .custom(0)])
        #expect(rows(content.days[0]).map(\.supersetGroup) == [1, 1, nil, nil, nil])
        #expect(rows(content.days[0])[2].setTargets == [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 8, repsMax: 10),
                                                        SetTarget(repsMin: 6, repsMax: 8)])
        #expect(content.week == [0, nil, 1, nil, 0, nil, 2])
        #expect(content.days.map(\.name) == ["Circuit", "Fractionné", "Sortie longue", "Rappel"])
    }

    @Test("a row whose custom exercise no longer exists is left out, and the others keep their order")
    func aRowWithoutItsExerciseIsLeftOut() {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let withoutTheHold = sample.userExercises.filter { $0.name != "Gainage sur ballon" }
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: withoutTheHold)
        #expect(rows(content.days[0]).map(\.reference) == [.catalog("plank"), .custom(0), .catalog("push-up")])
        #expect(content.customExercises.map { $0?.name } == ["Tirage maison"])
    }

    @Test("a custom exercise without a name that can be shown is left out with its rows")
    func aCustomExerciseWithoutANameIsLeftOut() {
        var sample = SharedProgramSamples.homeProgram(now: now)
        for index in sample.userExercises.indices where sample.userExercises[index].name == "Tirage maison" {
            sample.userExercises[index].name = " \n\u{00A0}"
        }
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        #expect(rows(content.days[0]).map(\.reference) == [.custom(0), .catalog("plank"), .catalog("push-up"), .custom(0)])
        #expect(content.customExercises.map { $0?.name } == ["Gainage sur ballon"])
    }

    @Test("names are written as a reader shows them: on one line, trimmed, 80 characters at most")
    func namesAreWrittenClean() {
        var sample = SharedProgramSamples.homeProgram(now: now)
        sample.program.name = "  Maison\n2027 "
        sample.program.days[0].name = String(repeating: "a", count: 100)
        sample.userExercises[0].name = "\tTirage maison "
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        #expect(content.name == "Maison 2027")
        #expect(content.days[0].name == String(repeating: "a", count: 80))
        #expect(content.customExercises.map { $0?.name } == ["Gainage sur ballon", "Tirage maison"])
    }

    @Test("secondary muscles are written in the order of the muscle list, without the primary muscle")
    func secondaryMusclesAreTidied() {
        var sample = SharedProgramSamples.homeProgram(now: now)
        sample.userExercises[0].secondaryMuscles = [.forearms, .lats, .biceps, .forearms]
        let content = ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)
        #expect(content.customExercises[1]?.secondaryMuscles == [.biceps, .forearms])
    }

    @Test("the days are written in their order, and the week follows them")
    func theDaysAreWrittenInOrder() {
        var program = SharedProgramSamples.homeProgram(now: now).program
        program.days.reverse()
        let content = ProgramLinkWriter.content(of: program, userExercises: [])
        #expect(content.days.map(\.name) == ["Circuit", "Fractionné", "Sortie longue", "Rappel"])
        #expect(content.week == [0, nil, 1, nil, 0, nil, 2])
    }

    @Test("a week is seven entries: one that names no day is a rest day, a short week is completed, a long one is cut")
    func theWeekIsSevenEntries() {
        var program = SharedProgramSamples.homeProgram(now: now).program
        let circuit = program.days[0].id
        program.weekLayout = [circuit, UUID(), nil]
        #expect(ProgramLinkWriter.content(of: program, userExercises: []).week == [0, nil, nil, nil, nil, nil, nil])
        program.weekLayout = Array(repeating: circuit, count: 9)
        #expect(ProgramLinkWriter.content(of: program, userExercises: []).week == [0, 0, 0, 0, 0, 0, 0])
        program.weekLayout = []
        #expect(ProgramLinkWriter.content(of: program, userExercises: []).week == [nil, nil, nil, nil, nil, nil, nil])
    }

    @Test("a run is written the way the editor reads it: one goal, and the blocks of guided intervals only")
    func aRunIsWrittenTheWayTheEditorReadsIt() {
        #expect(runDay { _ in } == SharedProgramRun(type: "easy", minutes: 40))
        #expect(runDay { $0.runTargetKm = 8 } == SharedProgramRun(type: "easy", minutes: 40))
        #expect(runDay { $0.runTargetMinutes = nil; $0.runTargetKm = 8.5 } == SharedProgramRun(type: "easy", kilometers: 8.5))
        #expect(runDay { $0.runTargetMinutes = nil } == SharedProgramRun(type: "easy"))
        #expect(runDay { $0.runType = nil } == SharedProgramRun(type: "easy", minutes: 40))
        #expect(runDay { $0.runType = .long; $0.runIntervals = .standard } == SharedProgramRun(type: "long", minutes: 40))
        #expect(runDay { $0.runType = .intervals } == SharedProgramRun(type: "intervals", minutes: 40))
        #expect(runDay { $0.runType = .intervals; $0.runIntervals = .standard }
            == SharedProgramRun(type: "intervals", intervals: .standard))
    }

    @Test("a run day carries no exercise, even when one is stored with it")
    func aRunDayCarriesNoExercise() {
        let run = runDay { day in
            day.exercises = [RoutineExercise(order: 0, exercise: .content(id: "plank"), sets: 3, repsMin: 30, repsMax: 60, targetRPE: 7,
                                             restSeconds: 60)]
        }
        #expect(run == SharedProgramRun(type: "easy", minutes: 40))
    }

    // MARK: - Address

    @Test("each bundled program gives an address whose link reads back as what was written", arguments: SharedProgramSamples.templateIDs)
    func eachBundledProgramComesBack(templateID: String) throws {
        let program = try SharedProgramSamples.template(templateID, now: now)
        let address = try ProgramLinkWriter.address(of: program, userExercises: [], french: true).get()
        let reading = SharedProgramLink.read(fragment: try fragment(of: address))
        #expect(reading == .program(ProgramLinkWriter.content(of: program, userExercises: [])))
    }

    @Test("a program with custom exercises, a superset, ranges per set and runs comes back too")
    func theHomeProgramComesBack() throws {
        let sample = SharedProgramSamples.homeProgram(now: now)
        let address = try ProgramLinkWriter.address(of: sample.program, userExercises: sample.userExercises, french: false).get()
        let reading = SharedProgramLink.read(fragment: try fragment(of: address))
        #expect(reading == .program(ProgramLinkWriter.content(of: sample.program, userExercises: sample.userExercises)))
    }

    @Test("the address is the page in French, or the English page")
    func theAddressIsThePageOfTheLanguage() throws {
        let program = try SharedProgramSamples.template("full-body", now: now)
        #expect(try ProgramLinkWriter.address(of: program, userExercises: [], french: true).get()
            .hasPrefix("https://pulserecovery.app/p#v1."))
        #expect(try ProgramLinkWriter.address(of: program, userExercises: [], french: false).get()
            .hasPrefix("https://pulserecovery.app/en/p#v1."))
    }

    @Test("the address of the six-day program stays under 700 characters")
    func theLargestBundledProgramStaysShort() throws {
        let program = try SharedProgramSamples.template("ppl-6", now: now)
        let address = try ProgramLinkWriter.address(of: program, userExercises: [], french: true).get()
        #expect(address.count < 700)
    }

    @Test("a program without a day cannot be shared")
    func aProgramWithoutADayCannotBeShared() {
        let program = Program(name: "Vide", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: [], createdAt: now,
                              updatedAt: now)
        #expect(ProgramLinkWriter.address(of: program, userExercises: [], french: true) == .failure(.noDay))
    }

    @Test("a program with more days than a link takes is too large, twenty days are shared")
    func tooManyDaysIsTooLarge() throws {
        func program(days count: Int) -> Program {
            let days = (0..<count).map { RoutineDay(order: $0, name: "Jour \($0 + 1)", kind: .strength) }
            return Program(name: "Long", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: days, createdAt: now,
                           updatedAt: now)
        }
        #expect(try ProgramLinkWriter.address(of: program(days: 20), userExercises: [], french: true).get().hasPrefix("https://"))
        #expect(ProgramLinkWriter.address(of: program(days: 21), userExercises: [], french: true) == .failure(.tooLarge))
    }

    @Test("a program whose address would pass 8,000 characters is too large")
    func anAddressOverTheLimitIsTooLarge() throws {
        var generator = PseudoRandom(seed: 2_026)
        func name() -> String {
            // Ideographs taken at random barely compress: sixty such names weigh more than a link can.
            String(String.UnicodeScalarView((0..<80).compactMap { _ in Unicode.Scalar(0x4E00 + generator.next(below: 20_000)) }))
        }
        let custom = (0..<40).map { _ in
            UserExercise(name: name(), primaryMuscle: .lats, secondaryMuscles: [], equipment: .cable, pattern: .verticalPull,
                         region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 90, createdAt: now,
                         updatedAt: now)
        }
        let days = (0..<20).map { index in
            RoutineDay(order: index, name: name(), kind: .strength, exercises: (0..<2).map { position in
                RoutineExercise(order: position, exercise: .user(id: custom[index * 2 + position].id), sets: 3, repsMin: 8, repsMax: 12,
                                targetRPE: 8, restSeconds: 90)
            })
        }
        let program = Program(name: "Trop grand", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: days,
                              createdAt: now, updatedAt: now)
        #expect(ProgramLinkWriter.address(of: program, userExercises: custom, french: true) == .failure(.tooLarge))
        let fragment = try #require(SharedProgramLink.fragment(for: ProgramLinkWriter.content(of: program, userExercises: custom)))
        #expect(fragment.count > SharedProgramLimits.fragmentLength)
        // The same program with short names is shared: only the size refused it.
        var short = program
        for index in short.days.indices { short.days[index].name = "Jour \(index + 1)" }
        let shortCustom = custom.enumerated().map { index, exercise in
            var renamed = exercise
            renamed.name = "Exercice \(index + 1)"
            return renamed
        }
        #expect(try ProgramLinkWriter.address(of: short, userExercises: shortCustom, french: true).get().count <= 8_000)
    }
}

/// A linear congruential generator: the same names at every run.
private struct PseudoRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next(below bound: UInt32) -> UInt32 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return UInt32(truncatingIfNeeded: state >> 33) % bound
    }
}
