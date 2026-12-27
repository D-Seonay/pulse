import Foundation
@testable import PulseDomain
import Testing

@Suite("Shared program links: the content a link carries")
struct SharedProgramContentTests {
    /// The example of the design document (§5.2), value for value.
    static let example = SharedProgram(
        name: "Haut / Bas",
        week: [0, nil, 1, nil, 0, nil, 2],
        days: [
            SharedProgramDay(name: "Haut", content: .strength([
                SharedProgramExercise(reference: .catalog("bench-press-barbell"), sets: 4, repsMin: 6, repsMax: 10, targetRPE: 8,
                                      restSeconds: 120),
                SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 10, repsMax: 15, targetRPE: 8.5, restSeconds: 60)
            ])),
            SharedProgramDay(name: "Bas", content: .strength([
                SharedProgramExercise(reference: .catalog("push-up"), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90,
                                      setTargets: [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 8, repsMax: 10),
                                                   SetTarget(repsMin: 8, repsMax: 10)])
            ])),
            SharedProgramDay(name: "Footing", content: .run(SharedProgramRun(type: "easy", minutes: 40)))
        ],
        customExercises: [
            SharedCustomExercise(name: "Tirage maison", primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable,
                                 pattern: .verticalPull, region: .upper, isCompound: true, incrementKg: 2.5, restSeconds: 90)
        ])

    /// Everything the format can say that the example does not.
    static let everythingElse = SharedProgram(
        name: "Maison",
        week: [0, 1, nil, 2, 3, nil, nil],
        days: [
            SharedProgramDay(name: "Circuit", content: .strength([
                SharedProgramExercise(reference: .custom(1), sets: 3, repsMin: 30, repsMax: 60, targetRPE: 7, restSeconds: 0,
                                      supersetGroup: 1),
                SharedProgramExercise(reference: .custom(3), sets: 2, repsMin: 5, repsMax: 8, targetRPE: 9.5, restSeconds: 45,
                                      supersetGroup: 1, setTargets: [SetTarget(repsMin: 5, repsMax: 6), SetTarget(repsMin: 7, repsMax: 8)]),
                SharedProgramExercise(reference: .catalog("plank"), sets: 1, repsMin: 20, repsMax: 20, targetRPE: 6, restSeconds: 15,
                                      setTargets: [])
            ])),
            SharedProgramDay(name: "", content: .run(SharedProgramRun(
                type: "intervals",
                intervals: IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400), recoverySeconds: 90,
                                           cooldownMinutes: 5)))),
            SharedProgramDay(name: "Seuil", content: .run(SharedProgramRun(
                type: "intervals",
                intervals: IntervalWorkout(warmupMinutes: 0, repetitions: 3, effort: .seconds(600), recoverySeconds: 0,
                                           cooldownMinutes: 0)))),
            SharedProgramDay(name: "Sortie longue", content: .run(SharedProgramRun(type: "long", kilometers: 12.5))),
            SharedProgramDay(name: "Vide", content: .strength([])),
            SharedProgramDay(name: "Libre", content: .run(SharedProgramRun(type: "")))
        ],
        customExercises: [
            nil,
            SharedCustomExercise(name: "Gainage sur ballon", primaryMuscle: .abs, secondaryMuscles: [.obliques, .hipFlexors],
                                 equipment: .bodyweight, pattern: .coreStability, region: .core, loadKind: .bodyweight,
                                 isUnilateral: true, tracksDuration: true, incrementKg: 0.25, restSeconds: 0),
            nil,
            SharedCustomExercise(name: "Fentes au mur", primaryMuscle: .quads, equipment: .dumbbell, pattern: .lunge, region: .lower,
                                 loadKind: .assisted)
        ])

    @Test("the example of the design document reads value for value")
    func theExampleReadsValueForValue() throws {
        let reading = SharedProgramLink.read(fragment: try SharedProgramFixture.example().fragment)
        #expect(reading == .program(Self.example))
    }

    @Test("the training days of the week and the exercises of every strength day are counted")
    func theFactsAreCounted() {
        #expect(Self.example.sessionsPerWeek == 4)
        #expect(Self.example.exerciseCount == 3)
        #expect(Self.everythingElse.sessionsPerWeek == 4)
        #expect(Self.everythingElse.exerciseCount == 3)
    }

    @Test("what the app writes for the example reads back as the example")
    func theExampleComesBack() throws {
        let fragment = try #require(SharedProgramLink.fragment(for: Self.example))
        #expect(fragment.hasPrefix("v1."))
        #expect(SharedProgramLink.read(fragment: fragment) == .program(Self.example))
    }

    @Test("a superset, ranges per set, guided intervals, a run in kilometers and an entry this version cannot represent come back")
    func everythingElseComesBack() throws {
        let fragment = try #require(SharedProgramLink.fragment(for: Self.everythingElse))
        #expect(SharedProgramLink.read(fragment: fragment) == .program(Self.everythingElse))
    }

    @Test("a link holds only the base64url alphabet after its version, without padding")
    func aLinkIsWrittenInBase64URL() throws {
        let fragment = try #require(SharedProgramLink.fragment(for: Self.everythingElse))
        let alphabet = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        #expect(fragment.dropFirst(3).allSatisfy(alphabet.contains))
    }

    @Test("a custom exercise at its defaults is written with its name and its four categories only")
    func defaultsAreLeftOut() throws {
        let program = SharedProgram(
            name: "Court", week: [0, nil, nil, nil, nil, nil, nil],
            days: [SharedProgramDay(name: "Jour", content: .strength([
                SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
            ]))],
            customExercises: [SharedCustomExercise(name: "Tirage", primaryMuscle: .lats, equipment: .cable, pattern: .verticalPull,
                                                   region: .upper)])
        let content = try SharedProgramTestLink.content(ofFragment: try #require(SharedProgramLink.fragment(for: program)))
        let entry = try #require((content["c"] as? [[String: Any]])?.first)
        #expect(entry.keys.sorted() == ["eq", "n", "pa", "pm", "rg"])
        let row = try #require(((content["d"] as? [[String: Any]])?.first?["x"] as? [[Any]])?.first)
        #expect(row.count == 6)
    }

    @Test("a program without custom exercises is written without the key")
    func noCustomExercisesNoKey() throws {
        let program = SharedProgram(name: "Course", week: [0, nil, nil, nil, nil, nil, nil],
                                    days: [SharedProgramDay(name: "Footing", content: .run(SharedProgramRun(type: "easy", minutes: 40)))])
        let content = try SharedProgramTestLink.content(ofFragment: try #require(SharedProgramLink.fragment(for: program)))
        #expect(content.keys.sorted() == ["d", "n", "w"])
        let run = try #require((content["d"] as? [[String: Any]])?.first?["r"] as? [String: Any])
        #expect(run.keys.sorted() == ["m", "y"])
    }

    @Test("a row is written with its superset group alone, or with a null group before its ranges per set")
    func aRowEndsWhereItCan() throws {
        let content = try SharedProgramTestLink.content(
            ofFragment: try #require(SharedProgramLink.fragment(for: Self.everythingElse)))
        let rows = try #require((content["d"] as? [[String: Any]])?.first?["x"] as? [[Any]])
        #expect(rows.map(\.count) == [7, 8, 8])
        #expect(rows[2][6] is NSNull)
    }

    @Test("a number that is not finite is written as zero rather than breaking the link")
    func aNumberThatIsNotFiniteIsWrittenAsZero() throws {
        var program = Self.example
        program.days[0].content = .strength([
            SharedProgramExercise(reference: .catalog("push-up"), sets: 3, repsMin: 8, repsMax: 12, targetRPE: .nan, restSeconds: 90)
        ])
        program.days[2].content = .run(SharedProgramRun(type: "long", kilometers: .infinity))
        program.customExercises[0]?.incrementKg = -.infinity
        let fragment = try #require(SharedProgramLink.fragment(for: program))
        guard case .program(let read) = SharedProgramLink.read(fragment: fragment) else {
            Issue.record("The link does not read as a program")
            return
        }
        guard case .strength(let rows) = read.days[0].content, case .run(let run) = read.days[2].content else {
            Issue.record("The days changed kind")
            return
        }
        #expect(rows.first?.targetRPE == 0)
        #expect(run.kilometers == 0)
        #expect(read.customExercises.first??.incrementKg == 0)
    }
}
