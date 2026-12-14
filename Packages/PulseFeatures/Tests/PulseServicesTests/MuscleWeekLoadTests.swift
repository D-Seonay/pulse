import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

struct MuscleWeekLoadTests {
    private let now = TestClock.date("2026-11-20T12:00")
    private var calendar: Calendar { TestClock.calendar }
    private let directory = ExerciseDirectory(library: .bundled, userExercises: [])

    private func session(daysAgo: Int, exercise: String, sets count: Int, warmups: Int = 0,
                         status: SessionStatus = .completed) -> WorkoutSession {
        let start = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
        let reference = ExerciseReference.content(id: exercise)
        let sets = (0..<warmups).map { WorkoutSet(order: $0, exercise: reference, exerciseName: "x", setType: .warmup) }
            + (0..<count).map { WorkoutSet(order: warmups + $0, exercise: reference, exerciseName: "x", setType: .working) }
        return WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse,
                              status: status, title: "Séance", sets: sets, createdAt: start, updatedAt: start)
    }

    @Test func countsPrimaryOneSecondaryHalfOverSevenDays() {
        let sessions = [
            session(daysAgo: 1, exercise: "bench-press-barbell", sets: 4, warmups: 2), // pectoraux principal, triceps secondaire
            session(daysAgo: 3, exercise: "triceps-pushdown-cable", sets: 3),          // triceps principal
            session(daysAgo: 9, exercise: "bench-press-barbell", sets: 5),             // hors fenêtre
            session(daysAgo: 2, exercise: "bench-press-barbell", sets: 5, status: .abandoned)
        ]
        #expect(MuscleWeekLoad.sets(for: .chest, in: sessions, directory: directory, now: now, calendar: calendar) == 4)
        #expect(MuscleWeekLoad.sets(for: .triceps, in: sessions, directory: directory, now: now, calendar: calendar) == 5)
        #expect(MuscleWeekLoad.sets(for: .calves, in: sessions, directory: directory, now: now, calendar: calendar) == 0)
    }
}
