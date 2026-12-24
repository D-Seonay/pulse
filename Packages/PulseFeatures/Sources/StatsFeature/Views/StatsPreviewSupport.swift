#if DEBUG
import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The fakes for the previews: a Stats tab in memory, on a fixed clock (Friday, November 20, noon) and eight weeks of
/// synthetic history (strength: push on Monday, pull on Wednesday and legs on Friday with rising loads, a run on
/// Saturday, a bike ride every other Sunday, measured nights with a few gaps and a few mornings estimated by check-in) and
/// the records that follow from it, with the program that plans them (for the week reviews). Without history: a user who
/// started today.
@MainActor
enum StatsPreviewSupport {
    nonisolated static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    nonisolated static let now: Date = {
        let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 11, day: 20, hour: 12)
        return components.date ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    static let historyDays = 56

    static func environment(withHistory: Bool = true) async -> StatsEnvironment {
        let clock: @Sendable () -> Date = { now }
        let library = ContentLibrary.bundled
        let profiles = InMemoryProfileRepository()
        let programs = InMemoryProgramRepository()
        let recoveries = InMemoryRecoveryRepository(calendar: calendar)
        let workouts = InMemoryWorkoutRepository()
        let userExercises = InMemoryUserExerciseRepository()
        let personalRecords = InMemoryPersonalRecordRepository()
        let settings = InMemoryExerciseSettingsRepository()
        let records = RecordsService(workouts: workouts, records: personalRecords, userExercises: userExercises, library: library,
                                     now: clock)
        let onboarded = withHistory ? day(-historyDays, hour: 9) : now
        let birth = calendar.date(from: DateComponents(year: 1998, month: 3, day: 14))
        let plan = program(createdAt: onboarded)
        try? await programs.save(plan)
        try? await profiles.save(UserProfile(firstName: "Mathéo", sex: .male, birthDate: birth, onboardingCompletedAt: onboarded,
                                             activeProgramID: withHistory ? plan.id : nil, createdAt: onboarded,
                                             updatedAt: onboarded))
        if withHistory {
            for session in sessions() { try? await workouts.save(session) }
            for night in nights() { try? await recoveries.save(night) }
            _ = try? await records.recomputeAll()
        }
        let importer = HevyImporter(workouts: workouts, userExercises: userExercises, records: records,
                                    mappings: InMemoryHevyMappingStore(), library: library, calendar: calendar, now: clock)
        let activeSession = ActiveSessionService(
            store: InMemoryActiveSessionStore(), workouts: workouts, profiles: profiles, settings: settings,
            userExercises: userExercises, records: records, library: library, restNotifier: StubRestTimerNotifier(),
            activity: StubSessionActivityController(), calendar: calendar, now: clock)
        let train = TrainEnvironment(
            profiles: profiles, programs: programs, recovery: recoveries, workouts: workouts, userExercises: userExercises,
            exerciseSettings: settings, personalRecords: personalRecords, records: records, importer: importer, library: library,
            activeSession: activeSession, calendar: calendar, now: clock)
        let service = StatsService(profiles: profiles, programs: programs, workouts: workouts, recoveries: recoveries,
                                   records: personalRecords, userExercises: userExercises, library: library, calendar: calendar,
                                   now: clock, exerciseSettings: settings)
        let health = ScenarioHealthSource(scenario: withHistory ? .goodNight : .noData, now: now, calendar: calendar)
        let weekReviews = WeekReviewService(
            profiles: profiles, programs: programs, workouts: workouts,
            scheduledDays: InMemoryScheduledDayRepository(calendar: calendar), recoveries: recoveries,
            userExercises: userExercises, library: library, calendar: calendar, now: clock)
        return StatsEnvironment(service: service, train: train, calendar: calendar, now: clock,
                                nights: NightDetailService(cache: InMemoryHealthSampleCache(), calendar: calendar, now: clock),
                                fitnessAge: FitnessAgeService(profiles: profiles, source: health, healthWasRequested: { true },
                                                              requestAccess: {}, calendar: calendar,
                                                              now: clock),
                                weekReviews: weekReviews,
                                // On the December 9 clock: the « Ton année » card shows at the top of the previews.
                                yearReview: YearReviewService(profiles: profiles, programs: programs, workouts: workouts,
                                                              recoveries: recoveries, userExercises: userExercises, library: library,
                                                              calendar: calendar, now: { YearReviewPreviewSupport.now }))
    }

    /// Push on Monday, pull on Wednesday, legs on Friday, a run on Saturday: the typical week of the synthetic sessions.
    private static func program(createdAt: Date) -> Program {
        let push = RoutineDay(order: 0, name: "Poussée", kind: .strength)
        let pull = RoutineDay(order: 1, name: "Tirage", kind: .strength)
        let legs = RoutineDay(order: 2, name: "Jambes", kind: .strength)
        let run = RoutineDay(order: 3, name: "Endurance", kind: .run, runType: .easy, runTargetMinutes: 45)
        return Program(name: "Poussée, tirage, jambes", sessionsPerWeek: 4,
                       weekLayout: [push.id, nil, pull.id, nil, legs.id, run.id, nil], days: [push, pull, legs, run],
                       createdAt: createdAt, updatedAt: createdAt)
    }

    /// The day `offset` (0 = today, negative = past) at the given hour.
    static func day(_ offset: Int, hour: Int) -> Date {
        let start = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(byAdding: .hour, value: hour, to: start) ?? start
    }

    /// The last week is a bit heavier than the others, for a ratio a bit above 1.
    private static func sessions() -> [WorkoutSession] {
        (1...historyDays).compactMap { back -> WorkoutSession? in
            let start = day(-back, hour: 18)
            let lastWeek = back <= 7
            switch calendar.component(.weekday, from: start) {
            case let weekday where [2, 4, 6].contains(weekday):
                return WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: .completed, title: "Séance",
                                      overallRPE: 7, tonnageKg: 7_500 + Double(back % 5) * 400,
                                      durationMinutes: lastWeek ? 70 : 60, sets: sets(weekday: weekday, back: back, at: start),
                                      createdAt: start, updatedAt: start)
            case 7:
                // A long run, three weeks back, for a 10 km time.
                let isLong = back / 7 == 3
                return WorkoutSession(startedAt: start, kind: .run, source: .appleHealth, status: .completed, title: "Course",
                                      overallRPE: 6, durationMinutes: isLong ? 58 : 45, distanceMeters: isLong ? 10_600 : 8_200,
                                      createdAt: start, updatedAt: start)
            case 1 where (back / 7).isMultiple(of: 2):
                return WorkoutSession(startedAt: start, kind: .ride, source: .appleHealth, status: .completed, title: "Vélo",
                                      overallRPE: 4, durationMinutes: 90, distanceMeters: 36_000, createdAt: start,
                                      updatedAt: start)
            default:
                return nil
            }
        }
    }

    /// Push on Monday, pull on Wednesday, legs on Friday: the load rises by 2.5 kg per week, the core has no sets of its own
    /// (it comes out as little worked) and the upper body outweighs the lower body.
    private static func sets(weekday: Int, back: Int, at start: Date) -> [WorkoutSet] {
        let progress = Double((historyDays - back) / 7) * 2.5
        var sets: [WorkoutSet] = []
        func lift(_ id: String, _ name: String, sets count: Int, reps: Int, kg: Double) {
            for _ in 0..<count {
                sets.append(WorkoutSet(order: sets.count + 1, exercise: .content(id: id), exerciseName: name, setType: .working,
                                       actualWeightKg: kg, actualReps: reps,
                                       completedAt: start.addingTimeInterval(Double(sets.count + 1) * 180)))
            }
        }
        switch weekday {
        case 2:
            lift("bench-press-barbell", "Développé couché à la barre", sets: 3, reps: 5, kg: 70 + progress)
            lift("overhead-press-barbell", "Développé militaire à la barre", sets: 3, reps: 6, kg: 40 + progress / 2)
            lift("triceps-pushdown-cable", "Extension triceps poulie haute", sets: 3, reps: 12, kg: 25)
        case 4:
            lift("barbell-row", "Rowing à la barre", sets: 3, reps: 8, kg: 60 + progress)
            lift("lat-pulldown-machine", "Tirage vertical machine convergente", sets: 3, reps: 10, kg: 55)
            lift("barbell-curl", "Curl à la barre", sets: 3, reps: 10, kg: 30)
        default:
            lift("back-squat-barbell", "Squat barre", sets: 3, reps: 5, kg: 90 + progress)
            lift("deadlift-barbell", "Soulevé de terre", sets: 1, reps: 5, kg: 110 + progress)
        }
        return sets
    }

    /// Nights wave around their baseline; one night in nine is missing, one morning in thirteen is estimated.
    private static func nights() -> [DailyRecovery] {
        (0..<historyDays).compactMap { back -> DailyRecovery? in
            guard back % 9 != 4 else { return nil }
            let date = day(-back, hour: 0)
            let wave = Double(back)
            let score = 72 + 14 * sin(wave * 0.7)
            let category: RecoveryCategory = score >= 84 ? .optimal
                : score >= 66 ? .normal
                : score >= 60 ? .moderateFatigue : .overreached
            guard back % 13 != 6 else {
                return DailyRecovery(day: date, score: 62, category: .moderateFatigue, isEstimated: true,
                                     missingFactors: Factor.allCases, calibration: .ready, createdAt: date, updatedAt: date)
            }
            return DailyRecovery(
                day: date, score: score, category: category, isEstimated: false, sdnnMs: 54 + 9 * sin(wave * 0.7),
                sdnnBaselineMs: 54 + wave * 0.04, restingHeartRate: 49 + 3 * cos(wave * 0.5), restingHeartRateBaseline: 49,
                asleepMinutes: Int(430 + 45 * sin(wave * 1.3)), deepMinutes: Int(82 + 12 * cos(wave)), calibration: .ready,
                createdAt: date, updatedAt: date)
        }
    }

    static func model(withHistory: Bool = true, view: StatsView = .load) async -> StatsModel {
        let model = StatsModel(environment: await environment(withHistory: withHistory))
        model.view = view
        return model
    }

    static func snapshot(period: StatsPeriod, withHistory: Bool = true) async -> StatsSnapshot? {
        try? await environment(withHistory: withHistory).service.snapshot(for: period)
    }
}

/// Prepares the preview model then shows the tab, which reads its stats when it appears.
struct StatsPreviewHost: View {
    var withHistory = true
    var view: StatsView = .load
    @State private var model: StatsModel?

    var body: some View {
        Group {
            if let model {
                StatsScreen(model: model)
            } else {
                ProgressView()
            }
        }
        .task { model = await StatsPreviewSupport.model(withHistory: withHistory, view: view) }
        .preferredColorScheme(.light)
    }
}

/// Computes the reading of a period then shows a single section, on the tab background.
struct StatsSectionPreview<Content: View>: View {
    var period: StatsPeriod = .month
    var withHistory = true
    @ViewBuilder let content: (StatsSnapshot, StatsWindow) -> Content
    @State private var snapshot: StatsSnapshot?

    var body: some View {
        ScrollView {
            if let snapshot {
                content(snapshot, StatsWindow(period: period, now: StatsPreviewSupport.now, calendar: StatsPreviewSupport.calendar))
                    .padding(PulseMetrics.spacing)
            } else {
                ProgressView()
            }
        }
        .background(PulsePalette.background)
        .task { snapshot = await StatsPreviewSupport.snapshot(period: period, withHistory: withHistory) }
        .preferredColorScheme(.light)
    }
}

#Preview("Stats, Charge") {
    StatsPreviewHost()
}

#Preview("Stats, Biométrie") {
    StatsPreviewHost(view: .biometry)
}

#Preview("Stats, Records") {
    StatsPreviewHost(view: .records)
}

#Preview("Stats, nouvel utilisateur") {
    StatsPreviewHost(withHistory: false)
}

#Preview("Stats, accessibilité 3") {
    StatsPreviewHost()
        .dynamicTypeSize(.accessibility3)
}

#Preview("Stats, Biométrie, accessibilité 3") {
    StatsPreviewHost(view: .biometry)
        .dynamicTypeSize(.accessibility3)
}
#endif
