import Foundation
import PulseDomain
import PulseServices
import Testing

/// Les réponses de Siri et Raccourcis sur l'entraînement (issue #153) : 1RM estimé d'un exercice, records du mois, séances de
/// la semaine.
struct TrainingShortcutTests {
    private let now = TestClock.date("2026-11-26T19:00")   // un jeudi
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")

    private func record(_ exercise: ExerciseReference, _ name: String, _ kind: RecordKind, _ value: Double, weightKg: Double? = nil,
                        on day: String) -> PersonalRecord {
        let date = TestClock.date(day)
        return PersonalRecord(exercise: exercise, exerciseName: name, kind: kind, value: value, weightKg: weightKg, date: date,
                              createdAt: date, updatedAt: date)
    }

    private func session(_ day: String, _ kind: SessionKind = .strength, status: SessionStatus = .completed) -> WorkoutSession {
        let date = TestClock.date(day)
        return WorkoutSession(startedAt: date, kind: kind, source: .pulse, status: status, title: "Séance", createdAt: date,
                              updatedAt: date)
    }

    // MARK: - Exercice désigné

    @Test func anExerciseReferenceSurvivesItsShortcutIdentifier() {
        let user = ExerciseReference.user(id: UUID())
        #expect(ExerciseReference(shortcutID: bench.shortcutID) == bench)
        #expect(ExerciseReference(shortcutID: user.shortcutID) == user)
        #expect(ExerciseReference(shortcutID: "autre:chose") == nil)
    }

    @Test func exercisesWithAnEstimateComeFirstThenByName() {
        let directory = LiveFixtures.directory
        let records = [record(squat, "Squat", .estimatedOneRepMax, 120, on: "2026-11-02T18:00"),
                       record(bench, "Bench", .estimatedOneRepMax, 92.5, on: "2026-11-20T18:00")]
        let suggested = TrainingShortcut.suggestions(records: records, directory: directory)
        #expect(Array(suggested.prefix(2).map(\.reference)) == [bench, squat])
        let others = suggested.dropFirst(2).map(\.name)
        #expect(others == others.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func anExerciseIsFoundByPartOfItsNameWithoutAccents() {
        let found = TrainingShortcut.matching("developpe couche", records: [], directory: LiveFixtures.directory)
        #expect(found.contains { $0.reference == bench })
        #expect(found.allSatisfy { $0.name.folding(options: .diacriticInsensitive, locale: nil).lowercased().contains("developpe") })
    }

    // MARK: - 1RM estimé

    @Test func theEstimatedOneRepMaxIsTheBestOneWithItsDate() {
        let records = [record(bench, "Bench", .estimatedOneRepMax, 90, on: "2026-10-02T18:00"),
                       record(bench, "Bench", .estimatedOneRepMax, 92.46, on: "2026-11-20T18:00"),
                       record(bench, "Bench", .maxWeight, 85, on: "2026-11-20T18:00"),
                       record(squat, "Squat", .estimatedOneRepMax, 140, on: "2026-11-21T18:00")]
        #expect(TrainingShortcut.oneRepMax(of: bench, name: "Développé couché à la barre", records: records,
                                           calendar: TestClock.calendar)
                == "Développé couché à la barre : ton 1RM estimé est de 92,5 kg, le 20 novembre (formule de Brzycki).")
    }

    @Test func noEstimateYetSaysHowToGetOne() {
        #expect(TrainingShortcut.oneRepMax(of: bench, name: "Développé couché à la barre", records: [],
                                           calendar: TestClock.calendar)
                == """
                Pas encore de 1RM estimé pour Développé couché à la barre : il vient d'une série de 12 répétitions au plus avec \
                une charge.
                """)
    }

    // MARK: - Records du mois

    @Test func theRecordsOfTheMonthAreCountedAndNamed() {
        let records = [record(bench, "Développé couché", .estimatedOneRepMax, 92.5, on: "2026-11-20T18:00"),
                       record(bench, "Développé couché", .repsAtWeight, 8, weightKg: 80, on: "2026-11-20T18:00"),
                       record(squat, "Squat", .maxWeight, 120, on: "2026-11-03T18:00"),
                       record(squat, "Squat", .maxWeight, 110, on: "2026-10-30T18:00")]
        #expect(TrainingShortcut.monthRecords(records, now: now, calendar: TestClock.calendar)
                == """
                3 records ce mois-ci : Développé couché, 1RM estimé 92,5 kg ; Développé couché, 8 répétitions à 80 kg ; Squat, \
                charge max 120 kg.
                """)
    }

    @Test func manyRecordsNameTheThreeLatest() {
        let records = (1...5).map { record(bench, "Exercice \($0)", .maxWeight, Double(50 + $0), on: "2026-11-1\($0)T18:00") }
        #expect(TrainingShortcut.monthRecords(records, now: now, calendar: TestClock.calendar)
                == "5 records ce mois-ci, dont Exercice 5, charge max 55 kg ; Exercice 4, charge max 54 kg ; Exercice 3, charge max 53 kg.")
    }

    @Test func oneOrNoRecordIsSaidPlainly() {
        let one = [record(bench, "Développé couché", .maxWeight, 85, on: "2026-11-20T18:00")]
        #expect(TrainingShortcut.monthRecords(one, now: now, calendar: TestClock.calendar)
                == "1 record ce mois-ci : Développé couché, charge max 85 kg.")
        #expect(TrainingShortcut.monthRecords([], now: now, calendar: TestClock.calendar) == "Pas encore de record ce mois-ci.")
    }

    // MARK: - Séances de la semaine

    @Test func theWeekCountsFinishedSessionsByKind() {
        // Lundi 23 au dimanche 29 novembre : la séance du dimanche 22 et celle abandonnée ne comptent pas.
        let sessions = [session("2026-11-22T10:00"), session("2026-11-23T18:00"), session("2026-11-24T07:00", .run),
                        session("2026-11-25T18:00"), session("2026-11-26T12:00", status: .abandoned)]
        #expect(TrainingShortcut.weekSessions(sessions, now: now, calendar: TestClock.calendar)
                == "3 séances cette semaine : 2 de musculation et 1 course.")
    }

    @Test func aSingleKindIsSaidWithoutDetail() {
        #expect(TrainingShortcut.weekSessions([session("2026-11-23T18:00")], now: now, calendar: TestClock.calendar)
                == "1 séance de musculation cette semaine.")
        let runs = [session("2026-11-23T07:00", .run), session("2026-11-25T07:00", .run)]
        #expect(TrainingShortcut.weekSessions(runs, now: now, calendar: TestClock.calendar) == "2 courses cette semaine.")
        #expect(TrainingShortcut.weekSessions([], now: now, calendar: TestClock.calendar) == "Pas encore de séance cette semaine.")
    }

    @Test func ridesAreCountedToo() {
        let sessions = [session("2026-11-23T18:00", .ride), session("2026-11-24T18:00", .run), session("2026-11-25T18:00", .run)]
        #expect(TrainingShortcut.weekSessions(sessions, now: now, calendar: TestClock.calendar)
                == "3 séances cette semaine : 2 courses et 1 sortie vélo.")
    }
}
