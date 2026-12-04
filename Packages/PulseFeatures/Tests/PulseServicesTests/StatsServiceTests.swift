import Foundation
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

struct StatsServiceTests {
    @Test func snapshotOnFixture() async throws {
        let repositories = try await StatsFixtures.twentyWeeks()
        let snapshot = try await repositories.service().snapshot(for: .month)

        #expect(snapshot.period == .month)
        #expect(snapshot.load.today != nil)
        // La 12e semaine est manquée : la meilleure série (semaines 1 à 11) précède la série en cours (13e à 20e semaine).
        #expect(snapshot.attendance.best?.weeks == 11)
        #expect(snapshot.attendance.best?.firstWeek == StatsFixtures.monday(ofWeek: 1))
        #expect(snapshot.attendance.best?.lastWeek == StatsFixtures.monday(ofWeek: 11))
        #expect(snapshot.attendance.streak.streak == 8)
        #expect(snapshot.records.strength.first?.exercise == .content(id: "back-squat-barbell"))
        #expect(snapshot.records.runs[0].seconds != nil)
        #expect(snapshot.biometry.hrv != nil)
        #expect(snapshot.muscles.strengthSessions > 0)
    }

    @Test func runRecordsReadTheBestSegmentCache() async throws {
        let repositories = StatsRepositories()
        let start = StatsFixtures.now.addingTimeInterval(-3 * 86_400)
        let run = WorkoutSession(startedAt: start, kind: .run, source: .pulse, status: .completed, title: "Course",
                                 durationMinutes: 66, distanceMeters: 12_000, createdAt: start, updatedAt: start)
        try await repositories.workouts.save(run)
        await repositories.runEfforts.save([RunBestEfforts(id: run.id, efforts: [RunBestEffort(meters: 5_000, seconds: 1_350)])])

        let snapshot = try await repositories.service().snapshot(for: .month)
        #expect(snapshot.records.runs[0].seconds == 1_350 && snapshot.records.runs[0].isSegment)
        let summary = try await repositories.profileService().summary()
        #expect(summary.runs[0].seconds == 1_350)
    }

    /// RPE coupé sur la fiche d'un exercice : ses RPE sont masqués du RPE moyen, puis reviennent quand on le réactive.
    @Test func theAverageRPEHidesAnExerciseWhoseRPEIsTurnedOff() async throws {
        let repositories = StatsRepositories()
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let pullUp = ExerciseReference.content(id: "pull-up")
        let start = StatsFixtures.now.addingTimeInterval(-3 * 86_400)
        let sets = [WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .working,
                               actualWeightKg: 100, actualReps: 5, rpe: 8),
                    WorkoutSet(order: 1, exercise: pullUp, exerciseName: "Tractions", setType: .working, actualReps: 8, rpe: 6)]
        try await repositories.workouts.save(WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: .completed,
                                                            title: "Séance", sets: sets, createdAt: start, updatedAt: start))
        var settings = ExerciseSettings(exercise: pullUp, rpeEnabled: false, createdAt: start, updatedAt: start)
        try await repositories.exerciseSettings.save(settings)
        #expect(try await repositories.service().snapshot(for: .month).sessions.averageRPE?.value == 8)

        settings.rpeEnabled = true
        try await repositories.exerciseSettings.save(settings)
        #expect(try await repositories.service().snapshot(for: .month).sessions.averageRPE?.value == 7)
    }

    /// Deux lignes de réglages pour le tractions (restauration iCloud) : la plus récente, qui coupe le RPE, l'emporte comme sur
    /// la fiche. L'inverse (la plus récente le réactive) le laisse compter.
    @Test func theAverageRPEFollowsTheLatestSettingsRow() async throws {
        let repositories = StatsRepositories()
        let (pullUp, start) = try await saveBenchAndPullUp(in: repositories)
        let on = ExerciseSettings(exercise: pullUp, rpeEnabled: true, createdAt: start, updatedAt: start)
        let off = ExerciseSettings(exercise: pullUp, rpeEnabled: false, createdAt: start, updatedAt: start.addingTimeInterval(60))
        let newerOff = ListedExerciseSettingsRepository(rows: [off, on])
        #expect(try await repositories.service(settings: newerOff).snapshot(for: .month).sessions.averageRPE?.value == 8)
        var newerOn = on
        newerOn.updatedAt = start.addingTimeInterval(120)
        let reactivated = ListedExerciseSettingsRepository(rows: [off, newerOn])
        #expect(try await repositories.service(settings: reactivated).snapshot(for: .month).sessions.averageRPE?.value == 7)
    }

    /// Le masquage n'est pas essentiel : des réglages illisibles laissent l'écran s'afficher, tous les RPE comptés.
    @Test func unreadableSettingsDoNotFailTheSnapshot() async throws {
        let repositories = StatsRepositories()
        _ = try await saveBenchAndPullUp(in: repositories)
        let failing = ListedExerciseSettingsRepository(isFailing: true)
        #expect(try await repositories.service(settings: failing).snapshot(for: .month).sessions.averageRPE?.value == 7)
    }

    /// Une séance d'il y a trois jours : développé couché RPE 8, tractions RPE 6.
    private func saveBenchAndPullUp(in repositories: StatsRepositories) async throws -> (ExerciseReference, Date) {
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let pullUp = ExerciseReference.content(id: "pull-up")
        let start = StatsFixtures.now.addingTimeInterval(-3 * 86_400)
        let sets = [WorkoutSet(order: 0, exercise: bench, exerciseName: "Développé couché", setType: .working,
                               actualWeightKg: 100, actualReps: 5, rpe: 8),
                    WorkoutSet(order: 1, exercise: pullUp, exerciseName: "Tractions", setType: .working, actualReps: 8, rpe: 6)]
        try await repositories.workouts.save(WorkoutSession(startedAt: start, kind: .strength, source: .pulse, status: .completed,
                                                            title: "Séance", sets: sets, createdAt: start, updatedAt: start))
        return (pullUp, start)
    }

    @Test func emptyHistoryGivesEmptyViews() async throws {
        let snapshot = try await StatsRepositories().service().snapshot(for: .month)

        #expect(snapshot.load.today == nil)
        #expect(snapshot.load.daysUntilRatio != nil)
        #expect(snapshot.muscles.top.isEmpty)
        #expect(snapshot.attendance.weeks.count == 16)
        #expect(snapshot.records.runs.allSatisfy { $0.seconds == nil })
        #expect(snapshot.biometry.categories.count == 4)
    }

    @Test func aYearOfSessionsIsFast() async throws {
        let repositories = StatsRepositories()
        // 52 semaines de 5 séances de 20 séries, du lundi au vendredi.
        let plan = [StatsFixtures.push, StatsFixtures.pull, StatsFixtures.legs, StatsFixtures.push, StatsFixtures.legs]
        for number in 1...52 {
            // La dernière semaine est celle du 16 novembre ; `number` fait progresser les charges.
            let week = StatsFixtures.weeks - 52 + number
            for (offset, lifts) in plan.enumerated() {
                let start = StatsFixtures.day(offset, ofWeek: week, hour: 7)
                try await repositories.workouts.save(StatsFixtures.strengthSession(lifts, title: "Séance", start: start, week: number))
            }
        }
        let service = repositories.service()

        let clock = ContinuousClock()
        let elapsed = try await clock.measure { _ = try await service.snapshot(for: .year) }

        // Garde-fou en debug ; la cible de la spec est 200 ms sur l'iPhone en release.
        #expect(elapsed < .seconds(1))
    }
}
