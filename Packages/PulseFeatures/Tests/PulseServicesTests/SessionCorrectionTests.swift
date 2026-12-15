import Foundation
import PulseDomain
import PulseServices
import Testing

struct SessionCorrectionTests {
    private let now = TestClock.date("2026-11-20T12:00")

    private func session() -> WorkoutSession {
        let start = TestClock.date("2026-11-18T18:00")
        let bench = ExerciseReference.content(id: "bench-press")
        let sets = [
            WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .warmup, actualWeightKg: 40, actualReps: 10),
            WorkoutSet(order: 1, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 80, actualReps: 5),
            WorkoutSet(order: 2, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 80, actualReps: 4)
        ]
        return WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse,
                              status: .completed, title: "Push", tonnageKg: 720, sets: sets, createdAt: start, updatedAt: start)
    }

    @Test func startsFromTheWorkingSets() {
        let correction = SessionCorrection(session: session())
        #expect(correction.sets.count == 2 && correction.note.isEmpty && correction.overallRPE == nil)
    }

    @Test func appliesSetsNoteAndRPEAndRecomputesTonnage() throws {
        let original = session()
        var correction = SessionCorrection(session: original)
        correction.sets[1].reps = 5
        correction.sets[1].rpe = 9
        correction.note = "  Bonne séance \n"
        correction.overallRPE = 8

        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.sets.count == 3)
        #expect(corrected.sets[2].actualReps == 5 && corrected.sets[2].rpe == 9)
        #expect(corrected.note == "Bonne séance" && corrected.overallRPE == 8)
        #expect(corrected.tonnageKg == 800 && corrected.updatedAt == now)
        #expect(corrected.startedAt == original.startedAt)
    }

    @Test func removesSetsAndClearsZeroValues() throws {
        let original = session()
        var correction = SessionCorrection(session: original)
        correction.removedSetIDs = [original.sets[2].id]
        correction.sets[0].weightKg = 0

        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.sets.map(\.order) == [0, 1])
        #expect(corrected.sets[1].actualWeightKg == nil && corrected.tonnageKg == 0)
    }

    @Test func unchangedSessionKeepsItsDate() {
        let original = session()
        let corrected = SessionCorrection(session: original).applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.updatedAt == original.updatedAt)
    }

    // MARK: Times

    private func timed(start: String, end: String?, setTimes: [String?] = []) -> WorkoutSession {
        let bench = ExerciseReference.content(id: "bench-press")
        let sets = setTimes.enumerated().map { index, time in
            WorkoutSet(order: index, exercise: bench, exerciseName: "Développé couché", setType: .working, actualWeightKg: 80,
                       actualReps: 5, completedAt: time.map(TestClock.date))
        }
        let begin = TestClock.date(start)
        return WorkoutSession(startedAt: begin, endedAt: end.map(TestClock.date), kind: .strength, source: .pulse,
                              status: .completed, title: "Push", tonnageKg: 400 * Double(sets.count),
                              durationMinutes: end == nil ? nil : 60, sets: sets, createdAt: begin, updatedAt: begin)
    }

    @Test func startsFromTheSessionTimes() {
        let correction = SessionCorrection(session: session())
        #expect(correction.startedAt == TestClock.date("2026-11-18T18:00"))
        #expect(correction.endedAt == TestClock.date("2026-11-18T19:00"))
    }

    @Test func appliesNewTimesAndDuration() {
        let original = session()
        var correction = SessionCorrection(session: original)
        correction.endedAt = TestClock.date("2026-11-18T19:15")
        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.startedAt == original.startedAt && corrected.endedAt == TestClock.date("2026-11-18T19:15"))
        #expect(corrected.durationMinutes == 75 && corrected.updatedAt == now)
    }

    @Test func rescalesSetTimesIntoTheNewWindow() {
        let original = timed(start: "2026-11-18T18:00", end: "2026-11-18T19:00",
                             setTimes: ["2026-11-18T18:30", "2026-11-18T19:00"])
        var correction = SessionCorrection(session: original)
        correction.endedAt = TestClock.date("2026-11-18T18:30")
        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.sets.map(\.completedAt) == [TestClock.date("2026-11-18T18:15"), TestClock.date("2026-11-18T18:30")])
    }

    @Test func setsWithoutATimeStayWithout() {
        let original = timed(start: "2026-11-18T18:00", end: "2026-11-18T19:00", setTimes: [nil])
        var correction = SessionCorrection(session: original)
        correction.startedAt = TestClock.date("2026-11-18T18:20")
        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.sets[0].completedAt == nil && corrected.durationMinutes == 40)
    }

    @Test func untouchedTimesLeaveAMissingEndMissing() {
        let original = timed(start: "2026-11-18T18:00", end: nil)
        var correction = SessionCorrection(session: original)
        correction.note = "Corrigée"
        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.endedAt == nil && corrected.durationMinutes == nil && corrected.note == "Corrigée")
    }

    @Test func aSessionCanCrossMidnight() {
        let original = timed(start: "2026-11-18T23:30", end: "2026-11-19T00:30")
        var correction = SessionCorrection(session: original)
        correction.endedAt = TestClock.date("2026-11-19T00:40")
        #expect(correction.timesProblem(now: now) == nil)
        let corrected = correction.applied(to: original, loadKind: { _ in .external }, now: now)
        #expect(corrected.durationMinutes == 70)
    }

    @Test func rejectsAnEndBeforeTheStart() {
        var correction = SessionCorrection(session: session())
        correction.endedAt = correction.startedAt
        #expect(correction.timesProblem(now: now) == "La fin doit venir après le début.")
    }

    @Test func rejectsAnEndInTheFuture() {
        var correction = SessionCorrection(session: session())
        correction.endedAt = now.addingTimeInterval(60)
        #expect(correction.timesProblem(now: now) == "La fin ne peut pas être dans le futur.")
    }

    @Test func timesChangeOnlyWhenEdited() {
        let original = session()
        var correction = SessionCorrection(session: original)
        #expect(!correction.timesChanged(from: original))
        correction.startedAt = original.startedAt.addingTimeInterval(600)
        #expect(correction.timesChanged(from: original))
    }
}
