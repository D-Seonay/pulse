import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Siri and Shortcuts answers about training (issue #153): estimated 1RM of an exercise, records of the month, sessions of
/// the week.
struct TrainingShortcutTests {
    private let now = TestClock.date("2026-11-26T19:00")   // un jeudi
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")
    private let pullUp = ExerciseReference.content(id: "pull-up")

    private func record(_ exercise: ExerciseReference, _ name: String, _ kind: RecordKind, _ value: Double, weightKg: Double? = nil,
                        on day: String) -> PersonalRecord {
        let date = TestClock.date(day)
        return PersonalRecord(exercise: exercise, exerciseName: name, kind: kind, value: value, weightKg: weightKg, date: date,
                              setID: UUID(), createdAt: date, updatedAt: date)
    }

    /// Records all beaten (no first attempt), as `RecordBook` returns them.
    private func beaten(_ records: [PersonalRecord]) -> RecordBook.Result {
        RecordBook.Result(records: records, recordSetIDs: Set(records.compactMap(\.setID)))
    }

    /// A finished strength session with one working set of `exercise`, `weightKg` × `reps`.
    private func lifting(_ day: String, _ exercise: ExerciseReference, _ name: String, _ weightKg: Double,
                         _ reps: Int) -> WorkoutSession {
        let date = TestClock.date(day)
        let set = WorkoutSet(order: 0, exercise: exercise, exerciseName: name, setType: .working, actualWeightKg: weightKg,
                             actualReps: reps)
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Séance", sets: [set],
                              createdAt: date, updatedAt: date)
    }

    private func session(_ day: String, _ kind: SessionKind = .strength, status: SessionStatus = .completed) -> WorkoutSession {
        let date = TestClock.date(day)
        return WorkoutSession(startedAt: date, kind: kind, source: .pulse, status: status, title: "Séance", createdAt: date,
                              updatedAt: date)
    }

    // MARK: - Designated exercise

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

    // MARK: - Estimated 1RM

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

    // MARK: - Records of the month

    @Test func theRecordsOfTheMonthAreCountedAndNamed() {
        let records = [record(bench, "Développé couché", .estimatedOneRepMax, 92.5, on: "2026-11-20T18:00"),
                       record(bench, "Développé couché", .repsAtWeight, 8, weightKg: 80, on: "2026-11-20T18:00"),
                       record(squat, "Squat", .maxWeight, 120, on: "2026-11-03T18:00"),
                       record(squat, "Squat", .maxWeight, 110, on: "2026-10-30T18:00")]
        #expect(TrainingShortcut.monthRecords(beaten(records), now: now, calendar: TestClock.calendar)
                == """
                3 records ce mois-ci : Développé couché, 1RM estimé 92,5 kg ; Développé couché, 8 répétitions à 80 kg ; Squat, \
                charge max 120 kg.
                """)
    }

    @Test func manyRecordsNameTheThreeLatest() {
        let records = (1...5).map { record(bench, "Exercice \($0)", .maxWeight, Double(50 + $0), on: "2026-11-1\($0)T18:00") }
        #expect(TrainingShortcut.monthRecords(beaten(records), now: now, calendar: TestClock.calendar)
                == "5 records ce mois-ci, dont Exercice 5, charge max 55 kg ; Exercice 4, charge max 54 kg ; Exercice 3, charge max 53 kg.")
    }

    @Test func oneOrNoRecordIsSaidPlainly() {
        let one = [record(bench, "Développé couché", .maxWeight, 85, on: "2026-11-20T18:00")]
        #expect(TrainingShortcut.monthRecords(beaten(one), now: now, calendar: TestClock.calendar)
                == "1 record ce mois-ci : Développé couché, charge max 85 kg.")
        #expect(TrainingShortcut.monthRecords(beaten([]), now: now, calendar: TestClock.calendar) == "Pas encore de record ce mois-ci.")
    }

    @Test func firstTimesAreNotRecordsOfTheMonth() {
        // Five exercises done for the first time this month: their first values set the records (max load, 1RM)
        // without beating any. The end-of-session recap announces none, nor does Siri.
        let firsts = (1...5).map { index in
            lifting("2026-11-0\(index)T18:00", .content(id: "exercise-\(index)"), "Exercice \(index)", 50, 8)
        }
        let external: (ExerciseReference) -> LoadKind = { _ in .external }
        #expect(TrainingShortcut.monthRecords(sessions: firsts, loadKind: external, now: now, calendar: TestClock.calendar)
                == "Pas encore de record ce mois-ci.")
        // The bench press, already done in October, goes up to 85 kg: the set beats the max load and the estimated 1RM, two records
        // as in the recap.
        let bench = [lifting("2026-10-20T18:00", self.bench, "Développé couché", 80, 5),
                     lifting("2026-11-20T18:00", self.bench, "Développé couché", 85, 5)]
        let reply = TrainingShortcut.monthRecords(sessions: firsts + bench, loadKind: external, now: now,
                                                  calendar: TestClock.calendar)
        #expect(reply.hasPrefix("2 records ce mois-ci : "))
        #expect(reply.contains("Développé couché, charge max 85 kg") && reply.contains("Développé couché, 1RM estimé"))
        #expect(!reply.contains("Exercice"))
    }

    // MARK: - Unknown exercise

    /// The shortcut no longer reads the whole history (#214): the sessions of the month's exercises give the same sentence.
    @Test func theSessionsOfTheMonthsExercisesGiveTheSameRecords() async throws {
        let memory = InMemoryWorkoutRepository()
        let reads = ReadCountingWorkoutRepository(inner: memory)
        let history = [
            lifting("2026-08-03T18:00", bench, "Développé couché", 60, 5), lifting("2026-08-05T18:00", squat, "Squat", 100, 5),
            lifting("2026-09-10T18:00", pullUp, "Tractions", 0, 8), lifting("2026-10-12T18:00", squat, "Squat", 140, 5),
            lifting("2026-11-03T18:00", bench, "Développé couché", 62.5, 5), lifting("2026-11-10T18:00", pullUp, "Tractions", 0, 10),
            // Equaled, then beaten; a session of the month for an exercise never done before; a session after « maintenant ».
            lifting("2026-11-17T18:00", bench, "Développé couché", 62.5, 5), lifting("2026-11-24T18:00", bench, "Développé couché", 65, 5),
            lifting("2026-11-25T18:00", .content(id: "pec-deck-machine"), "Écarté", 40, 10),
            lifting("2026-11-27T18:00", bench, "Développé couché", 80, 5)
        ]
        for session in history { try await memory.save(session) }
        let directory = ExerciseDirectory(library: .bundled, userExercises: [])
        for moment in ["2026-11-26T19:00", "2026-11-01T00:00", "2026-10-31T23:00", "2026-12-15T12:00", "2026-07-01T12:00"] {
            let now = TestClock.date(moment)
            let whole = try await memory.sessions(from: .distantPast, to: now)
            await reads.reset()
            let bounded = try await TrainingShortcut.monthRecordSessions(in: reads, now: now, calendar: TestClock.calendar)
            #expect(await reads.readTheWholeHistory == false)
            #expect(TrainingShortcut.monthRecords(sessions: bounded, loadKind: directory.loadKind(of:), now: now,
                                                  calendar: TestClock.calendar)
                == TrainingShortcut.monthRecords(sessions: whole, loadKind: directory.loadKind(of:), now: now,
                                                 calendar: TestClock.calendar), "\(moment)")
        }
        let november = try await TrainingShortcut.monthRecordSessions(in: reads, now: now, calendar: TestClock.calendar)
        // The squat, absent from November, is not read.
        #expect(november.count == 7 && !november.contains { $0.sets.contains { $0.exercise == squat } })
        #expect(TrainingShortcut.monthRecords(sessions: november, loadKind: directory.loadKind(of:), now: now,
                                              calendar: TestClock.calendar).hasPrefix("5 records ce mois-ci"))
    }

    @Test func aRemovedExerciseIsSaidPlainly() {
        #expect(TrainingShortcut.unknownExercise == "Cet exercice n'est plus dans Pulse.")
    }

    // MARK: - Sessions of the week

    @Test func theWeekCountsFinishedSessionsByKind() {
        // Monday the 23rd to Sunday the 29th of November: the session of Sunday the 22nd and the abandoned one do not count.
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

    /// On a US iPhone (week starting Sunday), the week stays the Planning's: Monday to Sunday (#281).
    @Test func theWeekRunsFromMondayToSundayWhateverTheLocale() throws {
        var sundayFirst = TestClock.calendar
        sundayFirst.firstWeekday = 1
        let sunday = TestClock.date("2026-11-29T19:00")
        let sessions = [session("2026-11-22T10:00"), session("2026-11-23T18:00"), session("2026-11-29T10:00")]
        #expect(TrainingShortcut.weekSessions(sessions, now: sunday, calendar: sundayFirst)
                == "2 séances de musculation cette semaine.")
        let week = try #require(TrainingShortcut.week(of: sunday, calendar: sundayFirst))
        #expect(week.start == TestClock.date("2026-11-23T00:00") && week.end == TestClock.date("2026-11-30T00:00"))
    }

    @Test func ridesAreCountedToo() {
        let sessions = [session("2026-11-23T18:00", .ride), session("2026-11-24T18:00", .run), session("2026-11-25T18:00", .run)]
        #expect(TrainingShortcut.weekSessions(sessions, now: now, calendar: TestClock.calendar)
                == "3 séances cette semaine : 2 courses et 1 sortie vélo.")
    }

    @Test func activitiesAreCountedToo() {
        let sessions = [session("2026-11-23T18:00"), session("2026-11-24T18:00", .activity), session("2026-11-25T18:00", .activity)]
        #expect(TrainingShortcut.weekSessions(sessions, now: now, calendar: TestClock.calendar)
                == "3 séances cette semaine : 1 de musculation et 2 activités.")
        #expect(TrainingShortcut.weekSessions([session("2026-11-24T18:00", .activity)], now: now, calendar: TestClock.calendar)
                == "1 activité cette semaine.")
    }
}
