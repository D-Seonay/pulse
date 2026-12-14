import Foundation
import PulseDomain
import PulseLocaleTesting
@testable import PulsePersistence
import Testing

@Test func csvLineQuotesOnlyWhenNeeded() {
    #expect(CSVWriter.line(["a", nil, "1.5"]) == "a,,1.5")
    #expect(CSVWriter.line(["Dos ok, \"lourd\"", "x\ny"]) == "\"Dos ok, \"\"lourd\"\"\",\"x\ny\"")
    #expect(CSVWriter.line(["true", "2026-11-15T08:12:33+01:00"]) == "true,2026-11-15T08:12:33+01:00")
    #expect(CSVWriter.file(header: ["a", "b"], rows: [["1", nil]]) == "a,b\n1,\n")
}

@Test func workoutSetsHeaderIsExact() {
    let doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 1, contentVersion: "1.0.0", locale: "fr_FR")
    let tables = CSVTables.tables(from: doc, timeZone: TimeZone(identifier: "Europe/Paris") ?? .current)
    #expect(tables.count == StoreTable.exported.count)
    #expect(tables[.workoutSets]?.header == [
        "id", "session_id", "order", "content_exercise_id", "user_exercise_id", "exercise_name", "set_type", "superset_group",
        "planned_weight_kg", "planned_reps", "actual_weight_kg", "actual_reps", "rpe", "rest_seconds", "completed_at",
        "is_personal_record", "replaced_content_exercise_id", "replaced_user_exercise_id", "replacement_reason",
        "duration_seconds", "distance_meters"
    ])
    #expect(tables[.profile]?.header.first == "id")
    #expect(tables[.routineExercises]?.header.prefix(3) == ["id", "routine_day_id", "order"])
}

@Test func runTracksTableListsSplitsAndPointCount() throws {
    var doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 1, contentVersion: "1.0.0", locale: "fr_FR")
    let track = Sample.runTrack()
    doc.runTracks = [track]
    let tables = CSVTables.tables(from: doc, timeZone: TimeZone(identifier: "Europe/Paris") ?? .current)
    let runTracks = try #require(tables[.runTracks])
    #expect(runTracks.header == ["session_id", "split_seconds", "elevation_gain_meters", "interval_effort_repetitions",
                                 "interval_effort_seconds", "interval_effort_meters", "point_count"])
    #expect(runTracks.rows == [[track.id.uuidString, "330|172.5", "12", "", "", "", "4"]])
    #expect(CSVTables.readme(for: doc).contains("run_tracks.csv : tracé des courses Pulse : temps par km (secondes, joints par |)"))
}

@Test func runTracksAndRoutineDaysCarryGuidedIntervals() throws {
    var doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 12, contentVersion: "1.0.0", locale: "fr_FR")
    var track = Sample.runTrack()
    track.intervalEfforts = [RunIntervalEffort(repetition: 1, seconds: 92, distanceMeters: 400),
                             RunIntervalEffort(repetition: 2, seconds: 95.5, distanceMeters: nil),
                             RunIntervalEffort(repetition: 3, seconds: 90, distanceMeters: 401)]
    doc.runTracks = [track]
    let day = RoutineDay(order: 0, name: "Fractionné", kind: .run, runType: .intervals, runIntervals: .standard)
    doc.programs = [Program(name: "Course", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil], days: [day],
                            createdAt: Fixed.t0, updatedAt: Fixed.t0)]
    let tables = CSVTables.tables(from: doc, timeZone: TimeZone(identifier: "Europe/Paris") ?? .current)
    let runTracks = try #require(tables[.runTracks])
    // Une distance absente reste une case vide : chaque valeur garde le rang de son effort.
    #expect(runTracks.rows.first?[3] == "1|2|3" && runTracks.rows.first?[4] == "92|95.5|90"
        && runTracks.rows.first?[5] == "400||401")
    let days = try #require(tables[.routineDays])
    let column = try #require(days.header.firstIndex(of: "run_intervals"))
    #expect(days.rows.first?[column]
        == #"{"cooldownMinutes":10,"effort":{"meters":400},"recoverySeconds":90,"repetitions":6,"warmupMinutes":10}"#)
    #expect(CSVTables.readme(for: doc).contains("routine_days.csv : jours de chaque programme (fractionné guidé en JSON)"))
}

@Test func csvTablesFlattenSampleData() throws {
    var session = Sample.session(sets: 2)
    session.sets[1].replacedExercise = .user(id: UUID())
    var doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 1, contentVersion: "1.0.0", locale: "fr_FR")
    doc.workoutSessions = [session]
    doc.programs = [Sample.program(days: 1)]
    doc.dailyRecoveries = [Sample.recovery(estimated: true)]
    doc.checkIns = [Sample.checkIn()]
    doc.profile = UserProfile(createdAt: Fixed.t1, updatedAt: Fixed.t2)
    let tables = CSVTables.tables(from: doc, timeZone: TimeZone(identifier: "Europe/Paris") ?? .current)
    let sets = try #require(tables[.workoutSets])
    #expect(sets.rows.count == 2 && sets.rows[0][1] == session.id.uuidString && sets.rows[0][6] == "warmup")
    #expect(sets.rows[1][16] == nil && sets.rows[1][17] != nil && sets.rows[1][18] == "machineBusy")
    #expect(sets.rows[0][8] == "80" && sets.rows[0][12] == "8")
    let sessions = try #require(tables[.workoutSessions])
    #expect(sessions.rows[0][sessions.header.firstIndex(of: "note") ?? 0] == "Dos ok, \"lourd\" aujourd'hui")
    #expect(sessions.rows[0][sessions.header.firstIndex(of: "applied_adjustments") ?? 0]?.contains("\"kind\":\"volume\"") == true)
    let recoveries = try #require(tables[.dailyRecoveries])
    #expect(recoveries.rows[0][recoveries.header.firstIndex(of: "missing_factors") ?? 0] == "hrv|restingHeartRate")
    #expect(recoveries.rows[0][recoveries.header.firstIndex(of: "calibration") ?? 0] == "calibrating:7")
    let checkIns = try #require(tables[.checkIns])
    #expect(checkIns.header.contains("sleep_answer") && checkIns.rows[0][checkIns.header.firstIndex(of: "pain_answer") ?? 0] == "4")
    #expect(tables[.routineDays]?.rows.count == 1 && tables[.routineExercises]?.rows.count == 3)
    let profile = try #require(tables[.profile])
    #expect(profile.rows[0][profile.header.firstIndex(of: "available_plates_kg") ?? 0] == "25|20|15|10|5|2.5|1.25")
    #expect(CSVTables.readme(for: doc).contains("workout_sets.csv"))
}

/// Le bloc d'un programme (#247) sort en deux colonnes ; sans bloc, elles restent vides.
@Test func programsCarryTheirBlock() throws {
    var doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 18, contentVersion: "1.0.0", locale: "fr_FR")
    var blocked = Sample.program(days: 1)
    blocked.block = TrainingBlock(weeks: 6, startDayKey: "2026-12-14")
    doc.programs = [blocked, Sample.program(days: 1)]
    let tables = CSVTables.tables(from: doc, timeZone: TimeZone(identifier: "Europe/Paris") ?? .current)
    let programs = try #require(tables[.programs])
    let weeks = try #require(programs.header.firstIndex(of: "block_weeks"))
    let start = try #require(programs.header.firstIndex(of: "block_start_day"))
    #expect(programs.rows.map { [$0[weeks], $0[start]] } == [["6", "2026-12-14"], [nil, nil]])
}

/// Issue #269 : en anglais, l'en-tête et les descriptions du README sont traduits ; les noms de fichiers et de colonnes ne
/// changent pas (tableurs et scripts).
@Test func csvReadmeFollowsTheAppLanguageButNotTheColumns() {
    let doc = ExportDocument.empty(exportedAt: Fixed.t0, appVersion: "1.0 (1)", schemaVersion: 1, contentVersion: "1.0.0", locale: "en_US")
    let timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    let french = CSVTables.tables(from: doc, timeZone: timeZone)
    let (readme, english) = AppLanguage.inEnglish { (CSVTables.readme(for: doc), CSVTables.tables(from: doc, timeZone: timeZone)) }
    #expect(readme.hasPrefix("Pulse export 1.0 (1), format pulse-export v1, schema 1,\ncontent 1.0.0, exported on "))
    #expect(readme.contains("Units: weight in kg, distances in m, durations in minutes, rest in seconds."))
    #expect(readme.contains("workout_sets.csv: sets of each session"))
    #expect(!readme.contains("séances"))
    #expect(StoreTable.exported.allSatisfy { english[$0]?.header == french[$0]?.header })
}
