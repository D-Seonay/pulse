import Foundation
import PulseDomain
import PulseServices
import Testing

/// Le bilan d'un bloc fini (#247) et sa relance.
struct BlockReviewTests {
    private let calendar = TestClock.calendar
    private let programID = UUID()

    private func program(block: TrainingBlock? = TrainingBlock(weeks: 4, startDayKey: "2026-11-02")) -> Program {
        Program(id: programID, name: "Force", sessionsPerWeek: 3, weekLayout: Array(repeating: nil, count: 7), days: [],
                block: block, createdAt: .t0, updatedAt: .t0)
    }

    private func session(_ text: String, program: UUID?, records: Int = 0, status: SessionStatus = .completed) -> WorkoutSession {
        let date = TestClock.date(text)
        let sets = (0..<3).map { index in
            WorkoutSet(order: index, exercise: .content(id: "bench-press-barbell"), exerciseName: "Développé couché", setType: .working,
                       actualWeightKg: 80, actualReps: 5, completedAt: date, isPersonalRecord: index < records)
        }
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: status, programID: program, title: "Push",
                              sets: sets, createdAt: date, updatedAt: date)
    }

    @Test func theReviewCountsTheSessionsAndRecordsOfTheBlock() throws {
        // Bloc de 4 semaines : 2 au 29 novembre ; on est le mercredi 2 décembre.
        let now = TestClock.date("2026-12-02T08:00")
        let window = try #require(BlockReviewer.window(program: program(), now: now, calendar: calendar))
        #expect(window.start == TestClock.date("2026-11-02T00:00") && window.end == TestClock.date("2026-11-30T00:00"))
        let sessions = [session("2026-11-03T18:00", program: programID, records: 2),
                        session("2026-11-10T18:00", program: programID),
                        session("2026-11-12T18:00", program: UUID(), records: 1),
                        session("2026-11-14T18:00", program: programID, status: .abandoned),
                        session("2026-11-30T18:00", program: programID, records: 1)]
        let review = try #require(BlockReviewer.review(program: program(), sessions: sessions, now: now, calendar: calendar))
        #expect(review.sessionsDone == 2, "Les séances terminées du programme, pendant le bloc")
        #expect(review.records == 3, "Les records des séances terminées pendant le bloc, tous programmes confondus")
    }

    @Test func noReviewBeforeTheEndNorThreeWeeksAfter() {
        #expect(BlockReviewer.window(program: program(), now: TestClock.date("2026-11-29T20:00"), calendar: calendar) == nil)
        #expect(BlockReviewer.window(program: program(), now: TestClock.date("2026-12-20T20:00"), calendar: calendar) != nil)
        #expect(BlockReviewer.window(program: program(), now: TestClock.date("2026-12-21T08:00"), calendar: calendar) == nil)
        #expect(BlockReviewer.window(program: program(block: nil), now: TestClock.date("2026-12-02T08:00"), calendar: calendar) == nil)
    }

    @Test func aRelaunchedBlockHasItsOwnDismissal() throws {
        let dismissals = InMemoryBlockReviewDismissals()
        let first = BlockReview(programID: programID, block: TrainingBlock(weeks: 4, startDayKey: "2026-11-02"), sessionsDone: 0,
                                records: 0)
        dismissals.dismiss(first.dismissalKey)
        #expect(dismissals.isDismissed(first.dismissalKey))
        let relaunched = BlockReview(programID: programID, block: first.block.relaunched(on: TestClock.date("2026-12-02T08:00"),
                                                                                          calendar: calendar),
                                     sessionsDone: 0, records: 0)
        #expect(relaunched.block.startDayKey == "2026-12-07")
        #expect(!dismissals.isDismissed(relaunched.dismissalKey))
    }

    @Test func theRefresherRelaunchesTheBlockFromTheNextMonday() async throws {
        // Le mercredi 2 décembre : le bloc relancé commence le lundi 7.
        let fixture = RefresherFixture(scenario: .goodNight, at: "2026-12-02T08:00")
        try await fixture.programs.save(program())
        let saved = try await fixture.refresher.relaunchBlock(programID: programID)
        #expect(saved == TrainingBlock(weeks: 4, startDayKey: "2026-12-07"))
        #expect(try await fixture.programs.program(id: programID)?.block == saved)
        #expect(try await fixture.refresher.relaunchBlock(programID: UUID()) == nil)
    }

    @Test func thePassCarriesTheBlockWeekAndTheProgram() async throws {
        let fixture = RefresherFixture(scenario: .goodNight)
        try await fixture.adopt()
        let programID = try #require(try await fixture.profiles.load()?.activeProgramID)
        var adopted = try #require(try await fixture.programs.program(id: programID))
        // Le 2 novembre est un lundi : un bloc de 4 semaines commencé le 19 octobre est en semaine 3, l'intensification.
        adopted.block = TrainingBlock(weeks: 4, startDayKey: "2026-10-19")
        try await fixture.programs.save(adopted)
        let refresh = await fixture.refresher.refresh(origin: .foreground)
        #expect(refresh.program?.block == adopted.block)
        #expect(refresh.session.block?.week.number == 3 && refresh.session.block?.isIntensification == true)
        #expect(refresh.session.intensification != nil)
    }
}
