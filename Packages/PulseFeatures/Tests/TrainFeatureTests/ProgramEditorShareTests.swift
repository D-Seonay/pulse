import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing
@testable import TrainFeature

/// A program repository whose writes throw on demand.
private actor UnsavablePrograms: ProgramRepository {
    struct Failure: Error {}

    private let base: InMemoryProgramRepository
    private var fails = false

    init(base: InMemoryProgramRepository) {
        self.base = base
    }

    func setFails(_ value: Bool) {
        fails = value
    }

    func programs(includeArchived: Bool) async throws -> [Program] {
        try await base.programs(includeArchived: includeArchived)
    }

    func program(id: UUID) async throws -> Program? {
        try await base.program(id: id)
    }

    func save(_ program: Program) async throws {
        if fails { throw Failure() }
        try await base.save(program)
    }

    func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }
}

@MainActor
@Suite("Program editor: sharing the active program as a link")
struct ProgramEditorShareTests {
    private struct NotShared: Error {}

    /// A model loaded on a stored profile and no program.
    private func loadedModel(_ fixture: TrainFixture) async throws -> ProgramEditorModel {
        try await fixture.saveProfile()
        let model = ProgramEditorModel(environment: fixture.environment)
        await model.load()
        return model
    }

    /// The address the model shares, and what a reader makes of it.
    private func shared(_ model: ProgramEditorModel) throws -> (address: String, program: SharedProgram) {
        guard case .success(let url)? = model.shareLink else { throw NotShared() }
        let fragment = try #require(SharedProgramAddress.fragment(of: url))
        guard case .program(let program) = SharedProgramLink.read(fragment: fragment) else { throw NotShared() }
        return (url.absoluteString, program)
    }

    private func routine(_ name: String, order: Int, exercise: ExerciseReference = .content(id: "push-up")) -> RoutineDay {
        RoutineDay(order: order, name: name, kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: exercise, sets: 3, repsMin: 10, repsMax: 15, targetRPE: 8, restSeconds: 90)
        ])
    }

    // MARK: - The link

    @Test("the active program has a link to the French page of the site, which reads as the program")
    func theActiveProgramHasALink() async throws {
        let model = try await loadedModel(TrainFixture())
        try await model.adopt("upper-lower")
        let shared = try shared(model)
        #expect(shared.address.hasPrefix("https://pulserecovery.app/p#v1."))
        #expect(shared.program.name == "Haut / Bas")
        #expect(shared.program.name == model.program?.name)
        #expect(shared.program.days.map(\.name) == ["Haut A", "Bas A", "Haut B", "Bas B"])
        #expect(shared.program.sessionsPerWeek == 4)
    }

    @Test("the link follows the program: its name, its days and its week")
    func theLinkFollowsTheProgram() async throws {
        let model = try await loadedModel(TrainFixture())
        try await model.adopt("upper-lower")
        try await model.rename("Été")
        #expect(try shared(model).program.name == "Été")
        try await model.addRoutine(named: "Bonus")
        #expect(try shared(model).program.days.map(\.name) == ["Haut A", "Bas A", "Haut B", "Bas B", "Bonus"])
        try await model.assign(nil, to: .monday)
        let week = try shared(model).program.week
        #expect(week.first == .some(nil))
        #expect(week.count { $0 != nil } == 3)
    }

    @Test("an app in English shares the English page of the site")
    func anAppInEnglishSharesTheEnglishPage() async throws {
        let model = try await loadedModel(TrainFixture())
        try await model.adopt("upper-lower")
        await PulseLocale.$scoped.withValue(AppLanguage.english) { await model.load() }
        let shared = try shared(model)
        #expect(shared.address.hasPrefix("https://pulserecovery.app/en/p#v1."))
        #expect(shared.program.days.count == 4)
    }

    @Test("a program without a day cannot be shared; one routine is enough")
    func aProgramWithoutADayCannotBeShared() async throws {
        let model = try await loadedModel(TrainFixture())
        try await model.createEmpty(named: "Vide")
        #expect(model.shareLink == .failure(.noDay))
        try await model.addRoutine(named: "A")
        #expect(try shared(model).program.days.map(\.name) == ["A"])
    }

    @Test("a program that does not fit in a link says so")
    func aProgramTooLargeForALink() async throws {
        let fixture = TrainFixture()
        let days = (0...SharedProgramLimits.days).map { routine("Jour \($0 + 1)", order: $0) }
        let program = Program(name: "Trop", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: days,
                              createdAt: fixture.now, updatedAt: fixture.now)
        try await fixture.activate(program)
        let model = ProgramEditorModel(environment: fixture.environment)
        await model.load()
        #expect(model.shareLink == .failure(.tooLarge))
    }

    @Test("without an active program there is no link")
    func withoutAProgramThereIsNoLink() async throws {
        let model = try await loadedModel(TrainFixture())
        #expect(model.shareLink == nil)
        try await model.adopt("upper-lower")
        #expect(model.shareLink != nil)
        try await model.archive(try #require(model.program?.id))
        #expect(model.program == nil)
        #expect(model.shareLink == nil)
    }

    @Test("a custom exercise put in a routine travels in the link once the editor reads the program again")
    func aCustomExerciseTravelsInTheLink() async throws {
        let fixture = TrainFixture()
        var program = Program(name: "Maison", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7),
                              days: [routine("Dos", order: 0)], createdAt: fixture.now, updatedAt: fixture.now)
        try await fixture.activate(program)
        let model = ProgramEditorModel(environment: fixture.environment)
        await model.load()
        #expect(try shared(model).program.customExercises.isEmpty)
        // What the routine editor does while the program editor waits under it.
        let pull = UserExercise(name: "Tirage maison", primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable,
                                pattern: .verticalPull, region: .upper, isUnilateral: false, defaultIncrementKg: 2.5,
                                defaultRestSeconds: 90, createdAt: fixture.now, updatedAt: fixture.now)
        try await fixture.store(pull)
        program.days = [routine("Dos", order: 0, exercise: .user(id: pull.id))]
        try await fixture.programs.save(program)
        await model.load()
        #expect(try shared(model).program.customExercises.map { $0?.name } == ["Tirage maison"])
    }

    @Test("a custom exercise archived since, and still in a routine, travels in the link with its row")
    func anArchivedCustomExerciseTravelsInTheLink() async throws {
        let fixture = TrainFixture()
        let pull = UserExercise(name: "Tirage maison", primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable,
                                pattern: .verticalPull, region: .upper, isUnilateral: false, defaultIncrementKg: 2.5,
                                defaultRestSeconds: 90, isArchived: true, createdAt: fixture.now, updatedAt: fixture.now)
        try await fixture.store(pull)
        try await fixture.activate(Program(name: "Maison", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7),
                                           days: [routine("Dos", order: 0, exercise: .user(id: pull.id))],
                                           createdAt: fixture.now, updatedAt: fixture.now))
        let model = ProgramEditorModel(environment: fixture.environment)
        await model.load()
        let program = try shared(model).program
        #expect(program.customExercises.map { $0?.name } == ["Tirage maison"])
        guard case .strength(let rows)? = program.days.first?.content else { throw NotShared() }
        #expect(rows.map(\.reference) == [.custom(0)])
    }

    @Test("a change that cannot be saved leaves the link of the program as it was")
    func aFailedChangeLeavesTheLink() async throws {
        let fixture = TrainFixture()
        try await fixture.saveProfile()
        let programs = UnsavablePrograms(base: fixture.programs)
        var environment = fixture.environment
        environment.programs = programs
        let model = ProgramEditorModel(environment: environment)
        await model.load()
        try await model.adopt("upper-lower")
        let before = model.shareLink
        await programs.setFails(true)
        await #expect(throws: UnsavablePrograms.Failure.self) { try await model.rename("Été") }
        #expect(model.program?.name == "Haut / Bas")
        #expect(model.shareLink == before)
        #expect(try shared(model).program.name == "Haut / Bas")
    }

    // MARK: - The tap and the texts

    @Test("each tap on the share row is counted, with nothing of the program")
    func eachTapIsCounted() async throws {
        let fixture = TrainFixture()
        let model = try await loadedModel(fixture)
        try await model.adopt("upper-lower")
        #expect(fixture.analytics.events.isEmpty)
        model.shareTapped()
        model.shareTapped()
        #expect(fixture.analytics.events == [.programShared, .programShared])
    }

    @Test("the message that goes with the link names the program")
    func theShareMessage() {
        #expect(TrainText.shareMessage(programName: "Haut / Bas") == "Mon programme « Haut / Bas » sur Pulse")
        AppLanguage.inEnglish {
            #expect(TrainText.shareMessage(programName: "Haut / Bas") == "My program “Haut / Bas” on Pulse")
        }
    }

    @Test("the note under the row says what the link holds, or why there is none")
    func theShareNote() throws {
        let url = try #require(URL(string: "https://pulserecovery.app/p#v1.x"))
        let holds = "Le lien contient ton programme : jours, exercices, séries et repos. Toute personne qui a le lien peut le lire."
        #expect(TrainText.shareNote(.success(url)) == holds)
        #expect(TrainText.shareNote(.failure(.noDay)) == "Ajoute une routine ou une course pour partager ce programme.")
        let tooLarge = "Ce programme est trop grand pour tenir dans un lien. Retire des routines ou des exercices pour le partager."
        #expect(TrainText.shareNote(.failure(.tooLarge)) == tooLarge)
        AppLanguage.inEnglish {
            let holds = "The link contains your program: days, exercises, sets and rest. Anyone who has the link can read it."
            #expect(TrainText.shareNote(.success(url)) == holds)
            #expect(TrainText.shareNote(.failure(.noDay)) == "Add a routine or a run to share this program.")
            let tooLarge = "This program is too large to fit in a link. Remove routines or exercises to share it."
            #expect(TrainText.shareNote(.failure(.tooLarge)) == tooLarge)
        }
    }
}
