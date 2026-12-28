import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// Counts the calls of a callback.
@MainActor
private final class Tally {
    var calls = 0
}

/// Custom exercises that cannot be read nor written.
private struct UnreadableExercises: UserExerciseRepository {
    struct Failure: Error {}

    func all(includeArchived: Bool) async throws -> [UserExercise] { throw Failure() }
    func save(_ exercise: UserExercise) async throws { throw Failure() }
    func delete(id: UUID) async throws { throw Failure() }
}

@MainActor
@Suite("Received program: reading the link and adding the program")
struct ReceivedProgramModelTests {
    private let fixture = TrainFixture()
    private let changes = ChangeCounter()
    private let saved = Tally()

    /// The model of a link on the fixture, with its two callbacks counted.
    private func model(_ fragment: String = ReceivedProgramSamples.example, environment: TrainEnvironment? = nil) -> ReceivedProgramModel {
        ReceivedProgramModel(environment: environment ?? changes.environment(of: fixture), fragment: fragment) { [saved] in
            saved.calls += 1
        }
    }

    /// What the sheet shows once the link is read.
    private func summary(of model: ReceivedProgramModel) throws -> ReceivedProgramSummary {
        guard case .program(let summary) = model.content else { throw ReceivedProgramSamples.NotAProgram() }
        return summary
    }

    private func storedPrograms() async throws -> [Program] {
        try await fixture.programs.programs(includeArchived: true)
    }

    private func storedExercises() async throws -> [UserExercise] {
        try await fixture.environment.userExercises.all(includeArchived: true)
    }

    /// The pull of the example, as the user would already have it.
    private func ownPull(named name: String, timed: Bool = false, archived: Bool = false) -> UserExercise {
        UserExercise(name: name, primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable, pattern: .verticalPull,
                     region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 90, tracksDuration: timed,
                     isArchived: archived, createdAt: fixture.now, updatedAt: fixture.now)
    }

    // MARK: - Reading the link

    @Test("the example is read once: the program of the sender, and one link counted as read")
    func theExampleLoads() async throws {
        try await fixture.saveProfile()
        let model = model()
        #expect(model.content == .loading)
        #expect(fixture.analytics.events.isEmpty)
        await model.load()
        let summary = try summary(of: model)
        #expect(summary.name == "Haut / Bas")
        #expect(summary.sessionsLine == "4 séances par semaine")
        #expect(summary.week.map(\.detail) == ["Haut", "Repos", "Bas", "Repos", "Haut", "Repos", "Footing"])
        #expect(summary.days.map { $0.rows.map(\.title) } == [
            ["Développé couché à la barre", "Tirage maison"], ["Pompes"], ["Sortie facile · 40 min"]
        ])
        #expect(summary.notices == ["1 exercice créé par l'expéditeur sera ajouté à tes exercices."])
        #expect(!summary.mentionsCurrentProgram)
        #expect(fixture.analytics.events == [.programLinkOpened(.ok)])
        #expect(model.completion == nil)
        #expect(model.errorMessage == nil)
        #expect(!model.isSaving)

        await model.load()
        #expect(try self.summary(of: model) == summary)
        #expect(fixture.analytics.events == [.programLinkOpened(.ok)])
        #expect(try await storedPrograms().isEmpty, "Reading a link saves nothing")
        #expect(changes.calls == 0)
    }

    @Test("a link of a later version and a damaged link say so, are counted as such and add nothing")
    func theOtherOutcomes() async throws {
        try await fixture.saveProfile()
        let newer = model("v2.x")
        await newer.load()
        #expect(newer.content == .newer)
        let unreadable = model("")
        await unreadable.load()
        #expect(unreadable.content == .unreadable)
        #expect(fixture.analytics.events == [.programLinkOpened(.newer), .programLinkOpened(.invalid)])

        await newer.makeActive()
        await unreadable.addOnly()
        #expect(newer.completion == nil)
        #expect(unreadable.completion == nil)
        #expect(newer.errorMessage == nil)
        #expect(try await storedPrograms().isEmpty)
        #expect(changes.calls == 0)
        #expect(saved.calls == 0)
    }

    @Test("nothing is added before the link is read")
    func nothingIsAddedBeforeTheRead() async throws {
        try await fixture.saveProfile()
        let model = model()
        await model.makeActive()
        await model.addOnly()
        #expect(model.completion == nil)
        #expect(try await storedPrograms().isEmpty)
    }

    @Test("the user's active program makes the sheet say it stays")
    func theCurrentProgramIsMentioned() async throws {
        try await fixture.activate(Program(name: "Actuel", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7),
                                           days: [], createdAt: fixture.now, updatedAt: fixture.now))
        let model = model()
        await model.load()
        #expect(try summary(of: model).mentionsCurrentProgram)
    }

    @Test("a custom exercise the user already has, counted the same way, is not announced; counted otherwise, it is")
    func aKnownCustomExerciseIsNotAnnounced() async throws {
        try await fixture.saveProfile()
        try await fixture.store(ownPull(named: "tirage MAISON"))
        let known = model()
        await known.load()
        #expect(try summary(of: known).notices.isEmpty)
        #expect(try summary(of: known).days.first?.rows.map(\.title) == ["Développé couché à la barre", "Tirage maison"])

        let other = TrainFixture()
        try await other.saveProfile()
        try await other.store(ownPull(named: "Tirage maison", timed: true))
        let counted = ReceivedProgramModel(environment: other.environment, fragment: ReceivedProgramSamples.example)
        await counted.load()
        #expect(try summary(of: counted).notices == ["1 exercice créé par l'expéditeur sera ajouté à tes exercices."])
    }

    @Test("when the user's exercises cannot be read, the program still shows, with every exercise of the link announced")
    func unreadableExercisesStillShowTheProgram() async throws {
        try await fixture.saveProfile()
        var environment = changes.environment(of: fixture)
        environment.userExercises = UnreadableExercises()
        let model = model(environment: environment)
        await model.load()
        #expect(try summary(of: model).notices == ["1 exercice créé par l'expéditeur sera ajouté à tes exercices."])
        await model.makeActive()
        #expect(model.errorMessage == "Pulse n'a pas pu ajouter ce programme.")
        #expect(model.completion == nil)
        #expect(try await storedPrograms().isEmpty)
    }

    // MARK: - « En faire mon programme »

    @Test("« En faire mon programme » saves the program with its custom exercise, makes it active and tells the app once")
    func makeActiveSavesAndActivates() async throws {
        try await fixture.saveProfile()
        let model = model()
        await model.load()
        await model.makeActive()
        #expect(model.completion == .activated)
        #expect(model.errorMessage == nil)
        #expect(!model.isSaving)
        let programs = try await storedPrograms()
        #expect(programs.map(\.name) == ["Haut / Bas"])
        #expect(programs.first?.createdAt == fixture.now)
        #expect(programs.first?.sessionsPerWeek == 4)
        #expect(try await fixture.profiles.load()?.activeProgramID == programs.first?.id)
        #expect(try await storedExercises().map(\.name) == ["Tirage maison"])
        #expect(changes.calls == 1)
        #expect(saved.calls == 1)
        #expect(fixture.analytics.events == [.programLinkOpened(.ok), .programImported(activated: true)])

        // A second tap, on either button, adds nothing more.
        await model.makeActive()
        await model.addOnly()
        #expect(model.completion == .activated)
        #expect(try await storedPrograms().count == 1)
        #expect(changes.calls == 1)
        #expect(saved.calls == 1)
        #expect(fixture.analytics.events.count == 2)
    }

    @Test("without a profile the program cannot be made active: the sheet says so and saves nothing; adding it alone works")
    func withoutAProfile() async throws {
        let model = model()
        await model.load()
        await model.makeActive()
        #expect(model.errorMessage == "Pulse n'a pas pu ajouter ce programme.")
        #expect(model.completion == nil)
        #expect(try await storedPrograms().isEmpty)
        #expect(try await storedExercises().isEmpty)
        #expect(changes.calls == 0)

        await model.addOnly()
        #expect(model.completion == .added)
        #expect(model.errorMessage == nil)
        #expect(try await storedPrograms().map(\.name) == ["Haut / Bas"])
    }

    // MARK: - « Ajouter sans l'activer »

    @Test("« Ajouter sans l'activer » saves the program and leaves the active one in place")
    func addOnlyLeavesTheActiveProgram() async throws {
        let current = Program(name: "Actuel", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: [],
                              createdAt: fixture.now, updatedAt: fixture.now)
        try await fixture.activate(current)
        let model = model()
        await model.load()
        await model.addOnly()
        #expect(model.completion == .added)
        #expect(model.errorMessage == nil)
        #expect(!model.isSaving)
        #expect(try await fixture.profiles.load()?.activeProgramID == current.id)
        #expect(Set(try await storedPrograms().map(\.name)) == ["Actuel", "Haut / Bas"])
        #expect(changes.calls == 1)
        #expect(saved.calls == 1)
        #expect(fixture.analytics.events == [.programLinkOpened(.ok), .programImported(activated: false)])

        await model.makeActive()
        #expect(model.completion == .added)
        #expect(try await fixture.profiles.load()?.activeProgramID == current.id)
        #expect(try await storedPrograms().count == 2)
    }

    // MARK: - Failures and double taps

    @Test("a save that fails says so, changes nothing visible and can be tried again")
    func aFailedSaveCanBeTriedAgain() async throws {
        try await fixture.saveProfile()
        let programs = UnsavablePrograms(base: fixture.programs)
        await programs.setFails(true)
        var environment = changes.environment(of: fixture)
        environment.programs = programs
        let model = model(environment: environment)
        await model.load()
        await model.makeActive()
        #expect(model.errorMessage == "Pulse n'a pas pu ajouter ce programme.")
        #expect(model.completion == nil)
        #expect(!model.isSaving)
        #expect(try await storedPrograms().isEmpty)
        #expect(try await fixture.profiles.load()?.activeProgramID == nil)
        #expect(changes.calls == 0)
        #expect(saved.calls == 0)
        #expect(fixture.analytics.events == [.programLinkOpened(.ok)])

        await programs.setFails(false)
        await model.makeActive()
        #expect(model.errorMessage == nil)
        #expect(model.completion == .activated)
        #expect(try await storedPrograms().map(\.name) == ["Haut / Bas"])
        // The exercise written before the failed save is found again by its name: it is not added twice.
        #expect(try await storedExercises().map(\.name) == ["Tirage maison"])
        #expect(changes.calls == 1)
        #expect(saved.calls == 1)
    }

    @Test("two taps at once add the program once")
    func twoTapsAtOnceAddOnce() async throws {
        try await fixture.saveProfile()
        let model = model()
        await model.load()
        async let first: Void = model.makeActive()
        async let second: Void = model.addOnly()
        _ = await (first, second)
        #expect(model.completion != nil)
        #expect(!model.isSaving)
        #expect(try await storedPrograms().count == 1)
        #expect(changes.calls == 1)
        #expect(saved.calls == 1)
        #expect(fixture.analytics.events.count == 2)
    }

    // MARK: - The tab

    @Test("the tab keeps the model of a request, and counts the programs received so that « Mon programme » reads again")
    func theTabKeepsTheModelOfARequest() async throws {
        try await fixture.saveProfile()
        let train = TrainModel(environment: fixture.environment)
        let request = UUID()
        let first = train.receivedProgramModel(id: request, fragment: ReceivedProgramSamples.example)
        #expect(train.receivedProgramModel(id: request, fragment: ReceivedProgramSamples.example) === first)
        let other = train.receivedProgramModel(id: UUID(), fragment: ReceivedProgramSamples.example)
        #expect(other !== first)

        let before = train.programsVersion
        await other.load()
        #expect(train.programsVersion == before, "Reading a link changes no program")
        await other.addOnly()
        #expect(train.programsVersion == before + 1)
        #expect(try await storedPrograms().map(\.name) == ["Haut / Bas"])
    }
}
