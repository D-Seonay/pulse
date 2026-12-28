import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// What the person who receives a link has on the phone, and an importer on it.
private struct Receiver {
    let programs = InMemoryProgramRepository()
    let userExercises = InMemoryUserExerciseRepository()
    let profiles = InMemoryProfileRepository()
    let analytics = RecordingAnalytics()
    let savedAt = TestClock.date("2026-12-27T10:05")

    var importer: ProgramImporter {
        importer(programs: programs)
    }

    func importer(programs: any ProgramRepository) -> ProgramImporter {
        let savedAt = savedAt
        return ProgramImporter(programs: programs, userExercises: userExercises, profiles: profiles, now: { savedAt },
                               analytics: analytics)
    }

    /// The custom exercises the rows of `program` name, row by row.
    func customExercises(of program: Program) -> [UUID] {
        program.days.flatMap { $0.exercises.compactMap(\.exercise.userID) }
    }
}

/// A program repository whose writes throw on demand.
private actor UnsavableProgramRepository: ProgramRepository {
    struct Failure: Error {}

    private let inner = InMemoryProgramRepository()
    private var fails = false

    func setFails(_ value: Bool) {
        fails = value
    }

    func programs(includeArchived: Bool) async throws -> [Program] {
        try await inner.programs(includeArchived: includeArchived)
    }

    func program(id: UUID) async throws -> Program? {
        try await inner.program(id: id)
    }

    func save(_ program: Program) async throws {
        if fails { throw Failure() }
        try await inner.save(program)
    }

    func delete(id: UUID) async throws {
        try await inner.delete(id: id)
    }
}

@Suite("Shared program links: saving a received program")
struct ProgramImporterTests: ReceivedLinkTesting {
    private let sentAt = TestClock.date("2026-11-02T08:00")

    /// « Maison » as its link reads: two custom exercises, « Gainage sur ballon » counted in time and « Tirage maison ».
    private func home() throws -> ReceivedProgram {
        let sample = SharedProgramSamples.homeProgram(now: sentAt)
        let fragment = try SharedProgramSamples.fragment(of: sample.program, userExercises: sample.userExercises)
        guard case .program(let received) = reader.read(fragment: fragment, now: later) else {
            throw SharedProgramSamples.NotAProgram()
        }
        return received
    }

    /// A row on the custom exercise at `index` of the link.
    private func customRow(_ index: Int) -> SharedProgramExercise {
        SharedProgramExercise(reference: .custom(index), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
    }

    /// An exercise the receiver already has, unlike the sender's in everything but its name.
    private func own(_ name: String, timed: Bool = false, archived: Bool = false) -> UserExercise {
        UserExercise(name: name, primaryMuscle: .chest, secondaryMuscles: [], equipment: .machine, pattern: .horizontalPush,
                     region: .upper, isUnilateral: false, defaultIncrementKg: 1, defaultRestSeconds: 60, tracksDuration: timed,
                     isArchived: archived, createdAt: sentAt, updatedAt: sentAt)
    }

    // MARK: - The program and its exercises

    @Test("saving adds the program as it was read and the custom exercises it uses")
    func savingAddsTheProgramAndItsExercises() async throws {
        let receiver = Receiver()
        let received = try home()
        let saved = try await receiver.importer.save(received, activate: false)
        #expect(saved == received.program)
        let programs = try await receiver.programs.programs(includeArchived: true)
        #expect(programs == [received.program])
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises.map(\.name) == ["Gainage sur ballon", "Tirage maison"])
        #expect(exercises == received.customExercises)
        #expect(Set(receiver.customExercises(of: saved)) == Set(exercises.map(\.id)))
        #expect(saved.templateID == nil)
        #expect(saved.block == nil)
        #expect(!saved.isArchived)
    }

    @Test("opening the same link again adds a second program and no exercise")
    func aSecondSaveAddsAProgramAndNoExercise() async throws {
        let receiver = Receiver()
        let first = try await receiver.importer.save(try home(), activate: false)
        let again = try home()
        let second = try await receiver.importer.save(again, activate: false)
        #expect(second.id != first.id)
        #expect(Set(second.days.map(\.id)).isDisjoint(with: first.days.map(\.id)))
        let programs = try await receiver.programs.programs(includeArchived: true)
        #expect(Set(programs.map(\.id)) == [first.id, second.id])
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises.count == 2)
        #expect(Set(receiver.customExercises(of: second)) == Set(exercises.map(\.id)))
        #expect(Set(receiver.customExercises(of: second)).isDisjoint(with: again.customExercises.map(\.id)))
        #expect(ProgramShape(second, userExercises: exercises) == ProgramShape(first, userExercises: exercises))
    }

    @Test("the exercises a save would add are known before it, and asking writes nothing")
    func theExercisesASaveWouldAdd() async throws {
        let receiver = Receiver()
        let received = try home()
        let before = try await receiver.importer.newExercises(for: received)
        #expect(before == received.customExercises)
        let written = try await receiver.userExercises.all(includeArchived: true)
        #expect(written.isEmpty)
        try await receiver.importer.save(received, activate: false)
        let after = try await receiver.importer.newExercises(for: try home())
        #expect(after.isEmpty)
    }

    // MARK: - Custom exercises the receiver already has

    @Test("an exercise the receiver has under the same name is reused, whatever the case and the accents")
    func aSameNamedExerciseIsReused() async throws {
        let receiver = Receiver()
        let (pull, press) = (own("TIRAGE MAISON"), own("Developpe"))
        try await receiver.userExercises.save(pull)
        try await receiver.userExercises.save(press)
        let received = try received([customRow(0), customRow(1), customRow(0)],
                                    customExercises: [custom("Tirage maison"), custom("Développé")])
        let new = try await receiver.importer.newExercises(for: received)
        #expect(new.isEmpty)
        let saved = try await receiver.importer.save(received, activate: false)
        #expect(receiver.customExercises(of: saved) == [pull.id, press.id, pull.id])
        // The exercises of the receiver stay theirs: the sender's muscles and settings do not replace them.
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises == [press, pull])
        // Nothing else of the program moved.
        #expect(saved.id == received.program.id)
        #expect(saved.days.map(\.id) == received.program.days.map(\.id))
        #expect(saved.days[0].exercises.map(\.id) == received.program.days[0].exercises.map(\.id))
        #expect(saved.weekLayout == received.program.weekLayout)
    }

    @Test("an exercise of the same name counted the other way is not reused: seconds never become reps", arguments: [true, false])
    func anExerciseCountedTheOtherWayIsNotReused(sentInSeconds: Bool) async throws {
        let receiver = Receiver()
        let mine = own("Chaise", timed: !sentInSeconds)
        try await receiver.userExercises.save(mine)
        let received = try received([customRow(0)], customExercises: [custom("chaise", timed: sentInSeconds)])
        let new = try await receiver.importer.newExercises(for: received)
        #expect(new == received.customExercises)
        let saved = try await receiver.importer.save(received, activate: false)
        #expect(receiver.customExercises(of: saved) == received.customExercises.map(\.id))
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises.count == 2)
        #expect(exercises.contains(mine))
        #expect(exercises.first { $0.id != mine.id }?.tracksDuration == sentInSeconds)
    }

    @Test("an archived exercise of the same name is not reused")
    func anArchivedExerciseIsNotReused() async throws {
        let receiver = Receiver()
        let archived = own("Tirage", archived: true)
        try await receiver.userExercises.save(archived)
        let received = try received([customRow(0)], customExercises: [custom("Tirage")])
        let saved = try await receiver.importer.save(received, activate: false)
        #expect(receiver.customExercises(of: saved) == received.customExercises.map(\.id))
        let all = try await receiver.userExercises.all(includeArchived: true)
        #expect(all.count == 2)
        #expect(all.contains(archived))
        let active = try await receiver.userExercises.all(includeArchived: false)
        #expect(active == received.customExercises)
    }

    @Test("two custom exercises of one link with the same name and the same unit become one exercise")
    func twoExercisesOfOneLinkBecomeOne() async throws {
        let receiver = Receiver()
        let received = try received([customRow(0), customRow(1), customRow(2)],
                                    customExercises: [custom("Tirage"), custom("TIRAGE"), custom("Tirage", timed: true)])
        #expect(received.customExercises.count == 3)
        let new = try await receiver.importer.newExercises(for: received)
        #expect(new == [received.customExercises[0], received.customExercises[2]])
        let saved = try await receiver.importer.save(received, activate: false)
        let (first, timed) = (received.customExercises[0].id, received.customExercises[2].id)
        #expect(receiver.customExercises(of: saved) == [first, first, timed])
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(Set(exercises.map(\.id)) == [first, timed])
    }

    // MARK: - The active program

    @Test("« En faire mon programme » makes the program active and leaves the previous one as it was")
    func activatingMakesTheProgramActive() async throws {
        let receiver = Receiver()
        let previous = try SharedProgramSamples.template("upper-lower", now: sentAt)
        try await receiver.programs.save(previous)
        try await receiver.profiles.save(UserProfile(activeProgramID: previous.id, createdAt: sentAt, updatedAt: sentAt))
        let saved = try await receiver.importer.save(try home(), activate: true)
        let profile = try #require(try await receiver.profiles.load())
        #expect(profile.activeProgramID == saved.id)
        #expect(profile.updatedAt == receiver.savedAt)
        let kept = try await receiver.programs.program(id: previous.id)
        #expect(kept == previous)
        let listed = try await receiver.programs.programs(includeArchived: false)
        #expect(Set(listed.map(\.id)) == [previous.id, saved.id])
    }

    @Test("« Ajouter sans l'activer » saves the program and leaves the profile as it was")
    func addingWithoutActivatingLeavesTheProfile() async throws {
        let receiver = Receiver()
        let previous = try SharedProgramSamples.template("upper-lower", now: sentAt)
        try await receiver.programs.save(previous)
        let profile = UserProfile(activeProgramID: previous.id, createdAt: sentAt, updatedAt: sentAt)
        try await receiver.profiles.save(profile)
        let saved = try await receiver.importer.save(try home(), activate: false)
        let after = try await receiver.profiles.load()
        #expect(after == profile)
        let stored = try await receiver.programs.program(id: saved.id)
        #expect(stored == saved)
    }

    @Test("without a profile nothing can become the active program, and nothing is saved")
    func withoutAProfileNothingIsActivated() async throws {
        let receiver = Receiver()
        let received = try home()
        await #expect(throws: ProgramImportError.noProfile) {
            try await receiver.importer.save(received, activate: true)
        }
        let programs = try await receiver.programs.programs(includeArchived: true)
        #expect(programs.isEmpty)
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises.isEmpty)
        #expect(receiver.analytics.events.isEmpty)
        // Adding without activating asks for no profile.
        let saved = try await receiver.importer.save(received, activate: false)
        let stored = try await receiver.programs.program(id: saved.id)
        #expect(stored == saved)
    }

    // MARK: - Failures and statistics

    @Test("a save that fails throws and counts no import; trying again adds the program and no second copy of its exercises")
    func aFailedSaveCountsNothing() async throws {
        let receiver = Receiver()
        let programs = UnsavableProgramRepository()
        let importer = receiver.importer(programs: programs)
        let received = try home()
        await programs.setFails(true)
        await #expect(throws: UnsavableProgramRepository.Failure.self) {
            try await importer.save(received, activate: false)
        }
        #expect(receiver.analytics.events.isEmpty)
        let none = try await programs.programs(includeArchived: true)
        #expect(none.isEmpty)
        await programs.setFails(false)
        let saved = try await importer.save(received, activate: false)
        let stored = try await programs.programs(includeArchived: true)
        #expect(stored == [saved])
        let exercises = try await receiver.userExercises.all(includeArchived: true)
        #expect(exercises == received.customExercises)
        #expect(Set(receiver.customExercises(of: saved)) == Set(exercises.map(\.id)))
        #expect(receiver.analytics.events == [.programImported(activated: false)])
    }

    @Test("each program saved counts one import, which says whether it became the active program")
    func eachSaveCountsOneImport() async throws {
        let receiver = Receiver()
        try await receiver.profiles.save(UserProfile(createdAt: sentAt, updatedAt: sentAt))
        try await receiver.importer.save(try home(), activate: true)
        try await receiver.importer.save(try home(), activate: false)
        #expect(receiver.analytics.events == [.programImported(activated: true), .programImported(activated: false)])
    }

    @Test("the three events of a shared program carry nothing of the program")
    func theEventsOfASharedProgram() {
        #expect(AnalyticsEvent.programShared == AnalyticsEvent(name: "program-shared"))
        #expect(AnalyticsEvent.programLinkOpened(.ok) == AnalyticsEvent(name: "program-link-opened", data: ["result": .string("ok")]))
        #expect(AnalyticsEvent.programLinkOpened(.invalid).data == ["result": .string("invalid")])
        #expect(AnalyticsEvent.programLinkOpened(.newer).data == ["result": .string("newer")])
        #expect(AnalyticsEvent.programImported(activated: true)
            == AnalyticsEvent(name: "program-imported", data: ["activated": .bool(true)]))
        #expect(AnalyticsEvent.programImported(activated: false).data == ["activated": .bool(false)])
    }
}
