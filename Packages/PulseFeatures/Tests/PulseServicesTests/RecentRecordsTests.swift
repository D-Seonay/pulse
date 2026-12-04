import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Les records récents de Stats › Records : une ligne par exercice et par séance, groupées par jour, avec le gain.
struct RecentRecordsTests {
    private let now = TestClock.date("2026-11-20T12:00")
    private var calendar: Calendar { TestClock.calendar }
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")
    private let directory = ExerciseDirectory(library: .bundled, userExercises: [])

    private func day(_ daysAgo: Int, hour: Int = 18) -> Date {
        calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now))?.addingTimeInterval(Double(hour) * 3_600)
            ?? now
    }

    private func session(daysAgo: Int, hour: Int = 18, _ lifts: [(ExerciseReference, [(Double, Int)])]) -> WorkoutSession {
        let start = day(daysAgo, hour: hour)
        var sets: [WorkoutSet] = []
        for (exercise, entries) in lifts {
            for (weight, reps) in entries {
                sets.append(WorkoutSet(order: sets.count, exercise: exercise, exerciseName: "Nom enregistré", setType: .working,
                                       actualWeightKg: weight, actualReps: reps))
            }
        }
        return WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: .completed, title: "Séance", sets: sets,
                              createdAt: start, updatedAt: start)
    }

    private func recent(_ sessions: [WorkoutSession]) -> [RecentRecordDay] {
        RecordStats.make(records: [], sessions: sessions, directory: directory, period: .month, now: now, calendar: calendar).recent
    }

    @Test func oneLinePerExerciseAndSessionGroupedByDayNewestFirst() {
        let days = recent([
            session(daysAgo: 10, [(bench, [(80, 5)]), (squat, [(100, 5)])]),
            session(daysAgo: 2, [(bench, [(82.5, 5)])]),
            session(daysAgo: 0, hour: 8, [(squat, [(105, 5)])]),
            session(daysAgo: 0, hour: 18, [(bench, [(85, 5)])])
        ])
        #expect(days.map(\.date) == [calendar.startOfDay(for: day(0)), calendar.startOfDay(for: day(2))])
        #expect(days.first?.lines.map(\.exercise) == [bench, squat])
        #expect(days.last?.lines.map(\.exercise) == [bench])
        #expect(days.first?.lines.first?.name == "Développé couché à la barre")
    }

    @Test func theMainCriterionComesFirstWithItsGain() throws {
        let days = recent([session(daysAgo: 5, [(bench, [(90, 5)])]), session(daysAgo: 1, [(bench, [(100, 6)])])])
        let line = try #require(days.first?.lines.first)
        #expect(line.main.criterion == .maxWeight)
        #expect(line.main.value == 100)
        #expect(line.main.gain == 10)
        #expect(line.loadKind == .external)
        // 1RM estimé, puis 3 et 5 reps à 100 kg en une seule pastille ; « à 1 rep » redirait la charge max.
        #expect(line.pills.count == 2)
        #expect(line.pills.first?.criterion?.criterion == .estimatedOneRepMax)
        #expect(line.pills.last == .tiers([3, 5], weightKg: 100))
    }

    @Test func tiersBeatenWithDifferentWeightsStaySeparate() {
        let beaten = [
            criterion(.maxWeight, 100), criterion(.weightAtReps(1), 100), criterion(.weightAtReps(3), 100),
            criterion(.weightAtReps(5), 95), criterion(.weightAtReps(8), 95), criterion(.weightAtReps(12), 95)
        ]
        #expect(RecentRecords.pills(of: Array(beaten.dropFirst())) == [
            .tiers([1, 3], weightKg: 100), .tiers([5, 8], weightKg: 95), .tiers([12], weightKg: 95)
        ])
    }

    @Test func atMostTenLines() {
        var sessions = [session(daysAgo: 29, [(bench, [(50, 5)])])]
        for index in 0..<12 { sessions.append(session(daysAgo: 28 - index * 2, [(bench, [(52.5 + Double(index) * 2.5, 5)])])) }
        let days = recent(sessions)
        #expect(days.flatMap(\.lines).count == RecentRecords.maximumLines)
        #expect(RecentRecords.maximumLines == 10)
        #expect(days.first?.date == calendar.startOfDay(for: day(6)))
    }

    @Test func recentRecordsIgnoreThePeriod() {
        let days = recent([session(daysAgo: 300, [(bench, [(80, 5)])]), session(daysAgo: 200, [(bench, [(85, 5)])])])
        #expect(days.count == 1)
    }

    private func criterion(_ criterion: RecordCriterion, _ value: Double) -> BeatenCriterion {
        BeatenCriterion(criterion: criterion, value: value, previous: value - 5, weightKg: value, reps: 5, setID: UUID())
    }
}
