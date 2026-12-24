import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing
@testable import TodayFeature

/// Program blocks as seen from Today (#247). Monday November 2, PPL 3: Push.
@MainActor
struct TodayModelBlockTests {
    /// Adopts PPL 3 with a block of `weeks` weeks that started on the Monday `start`.
    @discardableResult
    private func adopt(_ fixture: TodayFixture, weeks: Int, start: String) async throws -> Program {
        var program = try await fixture.adopt("ppl-3")
        program.block = TrainingBlock(weeks: weeks, startDayKey: start)
        try await fixture.programs.save(program)
        return program
    }

    private func strengthCard(_ model: TodayModel) -> StrengthCard? {
        if case .strength(let card) = model.card { card } else { nil }
    }

    @Test func thePlannedDeloadWeekLightensTheSessionWithoutAnOffer() async throws {
        let fixture = TodayFixture()
        try await adopt(fixture, weeks: 4, start: "2026-10-12")
        let model = fixture.makeModel()
        await model.refresh()
        let card = try #require(strengthCard(model))
        #expect(card.badge == .deload && card.title == "Push, décharge")
        #expect(card.blockNote == "Semaine 4 / 4 · Décharge prévue : volume −40 %, charges −10 %")
        #expect(model.session?.isPlannedDeload == true && model.deloadOffer == nil)
        let launch = try #require(model.sessionLaunch(startsOriginal: false))
        #expect(launch.applied.first == DeloadAdjuster.plannedAdjustment && launch.loadFactor == DeloadAdjuster.loadFactor)
        let why = try #require(model.why)
        #expect(why.changes.first?.title == DeloadAdjuster.plannedAdjustment.reason)
        #expect(why.changes.first?.detail?.hasPrefix("Semaine 4 / 4, la dernière du bloc") == true)
    }

    @Test func theIntensificationWeekRaisesTheTargetRPEAndSaysWhy() async throws {
        let fixture = TodayFixture()
        try await adopt(fixture, weeks: 4, start: "2026-10-19")
        let model = fixture.makeModel()
        await model.refresh()
        let card = try #require(strengthCard(model))
        #expect(card.blockNote == "Semaine 3 / 4 · Intensification : RPE visé + 0,5")
        #expect(card.showsWhy)
        let planned = try #require(model.session?.originalDay)
        let launch = try #require(model.sessionLaunch(startsOriginal: false))
        #expect(launch.applied.first?.kind == .blockIntensification)
        #expect(launch.day?.exercises.map(\.targetRPE) == planned.exercises.map { BlockAdjusterTesting.raised($0.targetRPE) })
        let line = try #require(model.why?.changes.first { $0.title == BlockAdjuster.intensificationAdjustment.reason })
        #expect(line.pill == "+0,5")
    }

    @Test func accumulationOnlyNamesTheWeek() async throws {
        let fixture = TodayFixture()
        try await adopt(fixture, weeks: 6, start: "2026-10-26")
        let model = fixture.makeModel()
        await model.refresh()
        #expect(strengthCard(model)?.blockNote == "Semaine 2 / 6 · Accumulation")
        #expect(model.sessionLaunch(startsOriginal: false)?.applied.contains { $0.kind == .blockIntensification } == false)
    }

    @Test func theEndOfTheBlockOffersAReviewAndARelaunch() async throws {
        let fixture = TodayFixture()
        // 4-week block from October 5 to November 1: it ends this Monday.
        let program = try await adopt(fixture, weeks: 4, start: "2026-10-05")
        let done = TodayClock.date("2026-10-20T18:00")
        let record = WorkoutSet(order: 0, exercise: .content(id: "bench-press-barbell"), exerciseName: "Développé couché",
                                setType: .working, actualWeightKg: 80, actualReps: 5, completedAt: done, isPersonalRecord: true)
        try await fixture.workouts.save(WorkoutSession(startedAt: done, kind: .strength, source: .pulse, status: .completed,
                                                       programID: program.id, title: "Push", sets: [record], createdAt: done,
                                                       updatedAt: done))
        let model = fixture.makeModel()
        await model.refresh()
        let review = try #require(model.blockReview)
        #expect(review.sessionsDone == 1 && review.records == 1)
        #expect(TodayModel.blockReviewMessage(review) == "4 semaines terminées : 1 séance faite, 1 record battu.")

        await model.relaunchBlock()
        #expect(model.blockReview == nil && model.blockEnd.error == nil)
        #expect(try await fixture.programs.program(id: program.id)?.block == TrainingBlock(weeks: 4, startDayKey: "2026-11-02"))
        #expect(strengthCard(model)?.blockNote == "Semaine 1 / 4 · Accumulation")
    }

    @Test func laterHidesTheReviewOfThisBlock() async throws {
        let fixture = TodayFixture()
        try await adopt(fixture, weeks: 4, start: "2026-10-05")
        let model = fixture.makeModel()
        await model.refresh()
        #expect(model.blockReview?.sessionsDone == 0)
        #expect(model.blockReview.map(TodayModel.blockReviewMessage)
            == "4 semaines terminées : aucune séance faite, pas de nouveau record cette fois.")
        model.postponeBlockReview()
        #expect(model.blockReview == nil)
        let again = fixture.makeModel()
        await again.refresh()
        #expect(again.blockReview == nil)
    }
}

/// The order of the notes in « Pourquoi » (#247): pains, then block, then score of the day.
struct WhyBlockOrderTests {
    @Test func painsThenBlockThenScore() throws {
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let fly = ExerciseReference.content(id: "pec-deck-machine")
        let day = RoutineDay(order: 0, name: "Push", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: fly, sets: 4, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
        ])
        let block = TrainingBlock(weeks: 4, startDayKey: "2026-10-19")
        let today = try #require(BlockSchedule.today(block: block, profile: nil, now: TodayClock.date("2026-11-02T08:00"),
                                                     calendar: TodayClock.calendar))
        let session = TodaySession(plannedDay: .strength(day), recovery: WhyFixture.recovery(),
                                   painChanges: [PainChange(exercise: bench, kind: .removed, area: .shoulders)], block: today)
        let changes = WhyChanges.make(recovery: WhyFixture.recovery(), session: session,
                                      directory: ExerciseDirectory(library: .bundled, userExercises: []), loadAdjustments: nil,
                                      listsLoads: false)
        #expect(changes.map(\.pill) == ["\u{2212}1", "+0,5", "\u{2212}1", "7,5", "+45"])
        #expect(changes[1].title == BlockAdjuster.intensificationAdjustment.reason)
        // Fatigue applies on top of the intensification: the raised RPE comes back down to 7.5.
        #expect(session.activeDay?.exercises.map(\.targetRPE) == [SessionAdjuster.fatigueRPECap])
    }
}

/// The expected raised RPE, recomputed here so as not to depend on the engine's internal access.
private enum BlockAdjusterTesting {
    static func raised(_ rpe: Double) -> Double {
        rpe >= 9 ? rpe : min(rpe + 0.5, 9)
    }
}
