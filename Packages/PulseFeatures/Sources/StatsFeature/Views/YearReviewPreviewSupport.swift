#if DEBUG
import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// Les bilans de l'année des aperçus, calculés par `YearReview.make` sur une horloge fixe (mercredi 9 décembre 2026, midi) :
/// une année entière (historique depuis 2025, poussée-tirage-jambes et une course par semaine, des vélos l'été, quelques
/// semaines manquées, des nuits mesurées dont la FC repos baisse), ou une personne arrivée le 24 novembre.
enum YearReviewPreviewSupport {
    static let calendar = StatsPreviewSupport.calendar

    static let now: Date = {
        let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 12, day: 9, hour: 12)
        return components.date ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    static func review(sinceNovember: Bool = false) -> YearReview? {
        let first = date(sinceNovember ? "2026-11-24" : "2025-10-06")
        var sessions = sessions(from: first)
        // Arrivée le mardi 24 novembre : sa première séance est ce jour-là, hors de la semaine type.
        if sinceNovember { sessions.append(strength(push, start: date("2026-11-24", hour: 19), week: 0)) }
        let fitness = sinceNovember ? nil
            : YearFitnessAgeChange(then: FitnessAge(years: 31), thenDate: date("2026-04-01"), now: FitnessAge(years: 28),
                                   nowDate: now)
        return YearReview.make(year: 2026, sessions: sessions, recoveries: sinceNovember ? [] : nights(),
                               directory: ExerciseDirectory(library: .bundled, userExercises: []), weeklyTarget: 3,
                               fitnessAge: fitness, now: now, calendar: calendar)
    }

    @MainActor
    static func model(sinceNovember: Bool = false) -> YearReviewModel? {
        review(sinceNovember: sinceNovember).map { YearReviewModel(review: $0, calendar: calendar) }
    }

    private static func date(_ text: String, hour: Int = 0) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: parts[0], month: parts[1], day: parts[2],
                                        hour: hour)
        return components.date ?? now
    }

    private struct Lift {
        let id: String
        let name: String
        let startKg: Double
        let weeklyKg: Double
        let reps: Int
    }

    private static let push = [Lift(id: "bench-press-barbell", name: "Développé couché", startKg: 70, weeklyKg: 0.4, reps: 5),
                               Lift(id: "overhead-press-barbell", name: "Développé militaire", startKg: 40, weeklyKg: 0.2, reps: 6),
                               Lift(id: "triceps-pushdown-cable", name: "Extensions triceps", startKg: 25, weeklyKg: 0.1, reps: 12)]
    private static let pull = [Lift(id: "deadlift-barbell", name: "Soulevé de terre", startKg: 110, weeklyKg: 0.8, reps: 5),
                               Lift(id: "barbell-row", name: "Rowing barre", startKg: 60, weeklyKg: 0.4, reps: 8),
                               Lift(id: "barbell-curl", name: "Curl barre", startKg: 25, weeklyKg: 0.1, reps: 10)]
    private static let legs = [Lift(id: "back-squat-barbell", name: "Squat", startKg: 90, weeklyKg: 0.9, reps: 5),
                               Lift(id: "romanian-deadlift-barbell", name: "Soulevé de terre roumain", startKg: 80, weeklyKg: 0.4, reps: 8),
                               Lift(id: "standing-calf-raise-machine", name: "Mollets debout", startKg: 60, weeklyKg: 0.2, reps: 12)]

    /// Lundi poussée, mercredi tirage, vendredi jambes, samedi course ; une semaine sur sept manquée, un vélo le dimanche l'été.
    private static func sessions(from first: Date) -> [WorkoutSession] {
        var sessions: [WorkoutSession] = []
        var monday = WeekSchedule.weekStart(of: first, calendar: calendar)
        var week = 0
        while monday < now {
            defer {
                monday = calendar.date(byAdding: .weekOfYear, value: 1, to: monday) ?? now
                week += 1
            }
            guard week % 7 != 5 else { continue }
            for (offset, lifts) in [(0, push), (2, pull), (4, legs)] {
                guard let day = calendar.date(byAdding: .hour, value: offset * 24 + 18, to: monday), day >= first, day < now else {
                    continue
                }
                sessions.append(strength(lifts, start: day, week: week))
            }
            if let saturday = calendar.date(byAdding: .hour, value: 5 * 24 + 10, to: monday), saturday >= first, saturday < now {
                sessions.append(WorkoutSession(startedAt: saturday, kind: .run, source: .appleHealth, status: .completed, title: "Course",
                                               overallRPE: 6, durationMinutes: 48, distanceMeters: 8_400 + Double(week % 4) * 600,
                                               createdAt: saturday, updatedAt: saturday))
            }
            let month = calendar.component(.month, from: monday)
            if (6...9).contains(month), week.isMultiple(of: 2),
               let sunday = calendar.date(byAdding: .hour, value: 6 * 24 + 9, to: monday), sunday >= first, sunday < now {
                sessions.append(WorkoutSession(startedAt: sunday, kind: .ride, source: .appleHealth, status: .completed, title: "Vélo",
                                               overallRPE: 4, durationMinutes: 95, distanceMeters: 38_000, createdAt: sunday,
                                               updatedAt: sunday))
            }
        }
        return sessions
    }

    private static func strength(_ lifts: [Lift], start: Date, week: Int) -> WorkoutSession {
        var sets: [WorkoutSet] = []
        for lift in lifts {
            let kg = ((lift.startKg + Double(week) * lift.weeklyKg) / 2.5).rounded() * 2.5
            for _ in 0..<4 {
                sets.append(WorkoutSet(order: sets.count, exercise: .content(id: lift.id), exerciseName: lift.name, setType: .working,
                                       actualWeightKg: kg, actualReps: lift.reps, rpe: 8))
            }
        }
        let tonnage = sets.reduce(0) { $0 + ($1.actualWeightKg ?? 0) * Double($1.actualReps ?? 0) }
        return WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_900), kind: .strength, source: .pulse,
                              status: .completed, title: "Séance", overallRPE: 7.5, tonnageKg: tonnage, durationMinutes: 65,
                              sets: sets, createdAt: start, updatedAt: start)
    }

    /// Une nuit mesurée par jour de 2026 jusqu'à hier : la FC repos passe de 58 à 53, la VFC de 44 à 52.
    private static func nights() -> [DailyRecovery] {
        let start = date("2026-01-01")
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0
        return (0..<days).compactMap { index in
            guard let day = calendar.date(byAdding: .day, value: index, to: start) else { return nil }
            let progress = Double(index) / Double(max(days, 1))
            let wave = sin(Double(index) * 0.9)
            return DailyRecovery(day: day, score: 75, category: .normal, isEstimated: false, sdnnMs: 44 + 8 * progress + 3 * wave,
                                 restingHeartRate: 58 - 5 * progress + wave, calibration: .ready, createdAt: day, updatedAt: day)
        }
    }
}

#Preview("Bilan de l'année") {
    if let model = YearReviewPreviewSupport.model() {
        YearReviewScreen(model: model)
    }
}

#Preview("Depuis le 24 novembre") {
    if let model = YearReviewPreviewSupport.model(sinceNovember: true) {
        YearReviewScreen(model: model)
    }
}
#endif
