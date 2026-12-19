import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// Les douleurs en cours d'année vues de l'accueil (#245). Lundi 2 novembre, PPL 3 : Push, avec un développé militaire et un
/// écarté aux haltères ajoutés, qui sollicitent l'épaule.
@MainActor
struct TodayModelPainTests {
    private let overheadPress = ExerciseReference.content(id: "overhead-press-barbell")
    private let fly = ExerciseReference.content(id: "dumbbell-fly")

    private func adoptPushWithShoulderWork(_ fixture: TodayFixture) async throws {
        var program = try await fixture.adopt("ppl-3")
        let push = try #require(program.days.firstIndex { $0.name == "Push" })
        for (offset, reference) in [overheadPress, fly].enumerated() {
            program.days[push].exercises.append(RoutineExercise(order: 10 + offset, exercise: reference, sets: 3, repsMin: 8,
                                                                repsMax: 12, targetRPE: 8, restSeconds: 90))
        }
        try await fixture.programs.save(program)
    }

    @Test func reportingAPainSetsTheZoneAsideAndSaysWhy() async throws {
        let fixture = TodayFixture()
        try await adoptPushWithShoulderWork(fixture)
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.session?.originalDay?.exercises.contains { $0.exercise == overheadPress } == true)
        #expect(model.offersPainReport && model.activePains.isEmpty && model.painFollowUp == nil)

        model.openPainReport()
        #expect(model.sheet == .painReport)
        let form = try #require(model.pain.form)
        form.area = .shoulders
        form.intensity = .pain
        await model.savePainReport()

        #expect(model.sheet == nil && model.activePains.map(\.area) == [.shoulders])
        let exercises = try #require(model.session?.originalDay?.exercises.map(\.exercise))
        #expect(!exercises.contains(overheadPress) && !exercises.contains(fly))
        let titles = try #require(model.why).changes.map(\.title)
        // L'écarté à la machine est déjà dans Push : le remplaçant est le suivant des alternatives.
        #expect(titles.contains { $0.hasPrefix("Écarté aux haltères remplacé par ") && $0.hasSuffix(" : épaule douloureuse") })
        #expect(titles.contains("Développé militaire à la barre retiré : épaule douloureuse"))
        #expect(!titles.contains("Rien à alléger aujourd'hui."))
        let launch = try #require(model.shownSessionLaunch())
        #expect(launch.day?.exercises.contains { $0.exercise == overheadPress } == false)
        // Le programme enregistré garde le développé militaire.
        let stored = try #require(try await fixture.programs.programs(includeArchived: false).first)
        #expect(stored.days.contains { $0.exercises.contains { $0.exercise == self.overheadPress } })
    }

    @Test func theFollowUpComesEveryThreeDaysAndHealedBringsTheExerciseBack() async throws {
        let fixture = TodayFixture()
        try await adoptPushWithShoulderWork(fixture)
        let started = TodayClock.date("2026-10-30T09:00")
        try await fixture.painEpisodes.save(PainEpisode(area: .shoulders, intensity: .pain, startedAt: started, createdAt: started,
                                                        updatedAt: started))
        let model = fixture.makeModel()
        await model.refresh()
        let asked = try #require(model.painFollowUp)
        #expect(asked.area == .shoulders && !model.advisesConsulting(asked))

        await model.answerPainFollowUp(.better)
        #expect(model.painFollowUp == nil && model.activePains.count == 1)

        fixture.clock.set("2026-11-05T08:00")
        await model.refresh()
        #expect(model.painFollowUp != nil)
        await model.answerPainFollowUp(.healed)
        #expect(model.painFollowUp == nil && model.activePains.isEmpty)
        #expect(model.session?.painChanges.isEmpty == true)
    }

    /// Deux épisodes actifs pour l'épaule, venus de deux appareils : l'accueil n'en montre qu'un, et « Guéri » rend la séance
    /// entière sans reposer la question (#277).
    @Test func twoActiveEpisodesOfTheSameZoneShowAsOneAndHealTogether() async throws {
        let fixture = TodayFixture()
        try await adoptPushWithShoulderWork(fixture)
        for day in ["2026-10-28T09:00", "2026-10-29T09:00"] {
            let started = TodayClock.date(day)
            try await fixture.painEpisodes.save(PainEpisode(area: .shoulders, intensity: .pain, startedAt: started,
                                                            createdAt: started, updatedAt: started))
        }
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.activePains.count == 1 && model.activePains.first?.startedAt == TodayClock.date("2026-10-28T09:00"))
        #expect(model.painFollowUp != nil)

        await model.answerPainFollowUp(.healed)
        #expect(model.activePains.isEmpty && model.painFollowUp == nil)
        #expect(model.session?.painChanges.isEmpty == true)
        #expect(model.session?.originalDay?.exercises.contains { $0.exercise == overheadPress } == true)
    }

    @Test func aZoneThatCannotBeUsedAdvisesToConsult() async throws {
        let fixture = TodayFixture()
        try await fixture.adopt("ppl-3")
        let now = fixture.clock.now
        try await fixture.painEpisodes.save(PainEpisode(area: .knees, intensity: .unusable, startedAt: now, createdAt: now,
                                                        updatedAt: now))
        let model = fixture.makeModel()
        await model.refresh()
        let knee = try #require(model.activePains.first)
        #expect(model.advisesConsulting(knee) && model.painDuration(knee) == "Depuis aujourd'hui")
    }

    @Test func painRowsInWhyNameTheExerciseAndTheZone() {
        let directory = ExerciseDirectory(library: .bundled, userExercises: [])
        let rows = WhyChanges.painChanges([
            PainChange(exercise: fly, kind: .replaced(by: .content(id: "pec-deck-machine")), area: .shoulders),
            PainChange(exercise: .content(id: "leg-extension-machine"), kind: .removed, area: .knees)
        ], directory: directory)
        #expect(rows.map(\.pill) == ["→", "\u{2212}1"])
        #expect(rows[1].title.hasSuffix("retiré : genou douloureux"))
        #expect(rows[0].detail != nil && rows[1].detail == nil)
        #expect(rows[0].detail?.hasSuffix("quand tu réponds « Guérie ».") == true)
    }

    /// « Guéri » s'accorde avec la zone de la question : « Ton épaule, ça va mieux ? », « Guérie ».
    @Test func healedAnswerAgreesWithTheArea() {
        #expect(PainFollowUpAnswer.healed.label(for: .shoulders) == "Guérie")
        #expect(PainFollowUpAnswer.healed.label(for: .knees) == "Guéri")
        #expect(PainFollowUpAnswer.better.label(for: .shoulders) == "Un peu mieux")
    }
}
