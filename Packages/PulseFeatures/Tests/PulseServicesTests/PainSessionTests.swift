import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Les douleurs en cours d'année dans la séance (#245) : la séance du jour sans les exercices écartés, le remplacement en séance
/// qui évite la zone, et la reprise allégée après la guérison.
struct PainSessionTests {
    private typealias Fix = LiveFixtures
    private let fly = ExerciseReference.content(id: "dumbbell-fly")
    private let overheadPress = ExerciseReference.content(id: "overhead-press-barbell")

    private func episode(_ area: PainArea, started: String, healed: String? = nil) -> PainEpisode {
        PainEpisode(area: area, intensity: .pain, startedAt: TestClock.date(started), healedAt: healed.map(TestClock.date),
                    createdAt: TestClock.date(started), updatedAt: TestClock.date(started))
    }

    @Test func theDayOfTheRefreshSetsAsideWhatHurtsWithoutTouchingTheProgram() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        try await fixture.adopt()
        let profile = try #require(try await fixture.profiles.load())
        let programID = try #require(profile.activeProgramID)
        var program = try #require(try await fixture.programs.program(id: programID))
        let pushIndex = try #require(program.days.firstIndex { $0.name == "Push" })
        program.days[pushIndex].exercises.append(Fix.exercise(fly, order: 10))
        program.days[pushIndex].exercises.append(Fix.exercise(overheadPress, order: 11))
        try await fixture.programs.save(program)
        try await fixture.pains.save(episode(.shoulders, started: "2026-11-01T09:00"))

        let refresh = await fixture.refresher.refresh(origin: .foreground)

        let exercises = try #require(refresh.session.originalDay?.exercises.map(\.exercise))
        #expect(!exercises.contains(fly) && !exercises.contains(overheadPress) && exercises.contains(.content(id: "pec-deck-machine")))
        #expect(refresh.session.painChanges.map(\.exercise) == [fly, overheadPress])
        // Le programme enregistré garde ses exercices.
        let stored = try #require(try await fixture.programs.program(id: program.id))
        #expect(stored.days[pushIndex].exercises.contains { $0.exercise == overheadPress })
    }

    @Test func withoutAnActivePainTheDayIsThePlannedOne() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        try await fixture.adopt()
        try await fixture.pains.save(episode(.shoulders, started: "2026-10-20T09:00", healed: "2026-10-25T09:00"))
        let refresh = await fixture.refresher.refresh(origin: .foreground)
        #expect(refresh.session.painChanges.isEmpty && refresh.session.originalDay?.name == "Push")
    }

    @Test func theAlternativesInSessionAvoidAnActivePain() {
        let bench = ReplacementPlanner.alternatives(for: .content(id: "triceps-pushdown-cable"), directory: Fix.directory,
                                                    profile: Fix.profile(), excluding: [], avoiding: [.shoulders])
        #expect(!bench.isEmpty && bench.allSatisfy { !($0.content?.riskAreas ?? []).contains(.shoulders) })
        let without = ReplacementPlanner.alternatives(for: .content(id: "triceps-pushdown-cable"), directory: Fix.directory,
                                                      profile: Fix.profile(), excluding: [])
        #expect(without.contains { ($0.content?.riskAreas ?? []).contains(.shoulders) })
    }

    @Test func theFirstSessionAfterTheHealingStartsLighter() async throws {
        let fixture = ActiveSessionFixture()
        // Le développé militaire, fait le 26 octobre à 50 kg ; l'épaule a guéri le 30.
        try await fixture.seedHistory([Fix.done(overheadPress, 50, 8), Fix.done(overheadPress, 50, 8), Fix.done(overheadPress, 50, 8)])
        try await fixture.pains.save(episode(.shoulders, started: "2026-10-25T09:00", healed: "2026-10-30T09:00"))
        let launch = Fix.launch(Fix.day([Fix.exercise(overheadPress)]), nil)

        let session = try await fixture.makeService().start(launch)

        let press = try #require(session.exercises.first)
        #expect(press.loadDrop?.text == "Reprise après ta douleur : −10 %")
        #expect(press.sets.filter { $0.setType != .warmup }.allSatisfy { ($0.proposed.weightKg ?? 50) < 50 })
    }

    @Test func noLighterReturnWhileThePainLastsOrOnceTheExerciseIsBack() async throws {
        let fixture = ActiveSessionFixture()
        try await fixture.seedHistory([Fix.done(overheadPress, 50, 8)])
        // Guérie avant la dernière séance : l'exercice est déjà revenu.
        try await fixture.pains.save(episode(.shoulders, started: "2026-10-20T09:00", healed: "2026-10-24T09:00"))
        let session = try await fixture.makeService().start(Fix.launch(Fix.day([Fix.exercise(overheadPress)]), nil))
        #expect(session.exercises.first?.loadDrop == nil)
    }
}
