import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// L'export Hevy n'a pas de fuseau : ses heures sont lues dans celui de l'appareil. Le même fichier réimporté depuis un autre
/// fuseau (ou importé par un second appareil ailleurs) ne doit pas doubler l'historique (#209).
struct HevyTimeZoneReimportTests {
    private let workouts = InMemoryWorkoutRepository()
    private let userExercises = InMemoryUserExerciseRepository()
    private let records = InMemoryPersonalRecordRepository()
    private let mappings = InMemoryHevyMappingStore()

    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    private let paris = calendar("Europe/Paris")
    private let montreal = calendar("America/Toronto")
    private let kolkata = calendar("Asia/Kolkata")

    private func importer(in calendar: Calendar) -> HevyImporter {
        let now = Date.t0
        let service = RecordsService(workouts: workouts, records: records, userExercises: userExercises, library: .bundled,
                                     now: { now })
        return HevyImporter(workouts: workouts, userExercises: userExercises, records: service, mappings: mappings,
                            library: .bundled, calendar: calendar, now: { now })
    }

    @discardableResult
    private func run(_ text: String, in calendar: Calendar) async throws -> HevyImportResult {
        let importer = importer(in: calendar)
        let preview = try await importer.preview(Data(text.utf8))
        let choices = Dictionary(uniqueKeysWithValues: preview.names.map { ($0.name, $0.choice) })
        return try await importer.run(preview, choices: choices, progress: { _ in })
    }

    private func sessionCount() async throws -> Int {
        try await workouts.sessions(from: .distantPast, to: .distantFuture).count
    }

    /// Une séance « Push » d'un jour de novembre 2026, à 18 h, avec deux séries de développé couché.
    private func push(day: Int, weight: String = "60") -> [String] {
        let (start, end) = ("\(day) nov. 2026, 18:00", "\(day) nov. 2026, 19:00")
        return [HevyFixtures.row("Développé Couché (Barre)", title: "Push", start: start, end: end, weight: weight, reps: "8"),
                HevyFixtures.row("Développé Couché (Barre)", title: "Push", start: start, end: end, weight: weight, reps: "6")]
    }

    private func csv(_ lines: [String]...) -> String {
        HevyFixtures.csv(lines.flatMap { $0 }.joined(separator: "\n"))
    }

    @Test func reimportingFromAnotherTimeZoneAddsNothing() async throws {
        #expect(try await run(HevyFixtures.csv, in: paris).importedSessions == 2)
        for calendar in [montreal, kolkata] {
            let preview = try await importer(in: calendar).preview(Data(HevyFixtures.csv.utf8))
            #expect(preview.newWorkouts.isEmpty && preview.duplicateCount == 2)
            #expect(try await run(HevyFixtures.csv, in: calendar).importedSessions == 0)
        }
        #expect(try await sessionCount() == 2)
    }

    /// Deux fois la même séance, deux jours de suite : chacune retrouve la sienne, et une troisième, nouvelle et identique, est
    /// importée une seule fois.
    @Test func identicalSessionsOnConsecutiveDaysAreMatchedOneToOne() async throws {
        try await run(csv(push(day: 3), push(day: 4)), in: paris)
        #expect(try await sessionCount() == 2)
        let preview = try await importer(in: montreal).preview(Data(csv(push(day: 3), push(day: 4), push(day: 5)).utf8))
        #expect(preview.duplicateCount == 2)
        #expect(preview.newWorkouts.map(\.startedAt) == [montreal.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 18))])
        #expect(try await run(csv(push(day: 3), push(day: 4), push(day: 5)), in: montreal).importedSessions == 1)
        #expect(try await sessionCount() == 3)
        #expect(try await run(csv(push(day: 3), push(day: 4), push(day: 5)), in: paris).importedSessions == 0)
    }

    /// Deux séances identiques à 24 h d'écart, importées à Tokyo puis réimportées à Los Angeles (17 h de décalage) : la plus
    /// proche de la première est celle du lendemain. L'appariement suit le décalage commun au fichier, pas la plus proche.
    @Test func identicalSessionsReimportedMoreThanTwelveHoursAwayDoNotCross() async throws {
        let (tokyo, losAngeles) = (Self.calendar("Asia/Tokyo"), Self.calendar("America/Los_Angeles"))
        try await run(csv(push(day: 3), push(day: 4)), in: tokyo)
        let preview = try await importer(in: losAngeles).preview(Data(csv(push(day: 3), push(day: 4)).utf8))
        #expect(preview.newWorkouts.isEmpty && preview.duplicateCount == 2)
        #expect(try await run(csv(push(day: 3), push(day: 4), push(day: 5)), in: losAngeles).importedSessions == 1)
        #expect(try await sessionCount() == 3)
    }

    /// Même titre, à quelques heures d'écart, mais d'autres séries : c'est une autre séance, pas un réimport décalé.
    @Test func aShiftedSessionWithOtherSetsIsNew() async throws {
        try await run(csv(push(day: 3)), in: paris)
        let other = [HevyFixtures.row("Développé Couché (Barre)", title: "Push", start: "3 nov. 2026, 12:00",
                                      end: "3 nov. 2026, 13:00", weight: "62.5", reps: "8")]
        let preview = try await importer(in: paris).preview(Data(csv(push(day: 3), other).utf8))
        #expect(preview.duplicateCount == 1 && preview.newWorkouts.count == 1)
        // Un décalage qui n'est pas celui d'un fuseau (un multiple de 15 min) n'est pas un réimport non plus.
        let odd = [HevyFixtures.row("Développé Couché (Barre)", title: "Push", start: "3 nov. 2026, 12:07",
                                    end: "3 nov. 2026, 13:07", weight: "60", reps: "8"),
                   HevyFixtures.row("Développé Couché (Barre)", title: "Push", start: "3 nov. 2026, 12:07",
                                    end: "3 nov. 2026, 13:07", weight: "60", reps: "6")]
        #expect(try await importer(in: paris).preview(Data(csv(odd).utf8)).newWorkouts.count == 1)
    }

    /// Un exercice ignoré au premier import (le tapis) manque dans la séance enregistrée : elle reste reconnue.
    @Test func aSessionImportedWithoutItsIgnoredExercisesIsStillRecognised() async throws {
        try await run(HevyFixtures.csv, in: paris)
        let stored = try await workouts.sessions(from: .distantPast, to: .distantFuture)
        #expect(stored.first { $0.title.hasPrefix("Push") }?.sets.count == 3)
        #expect(try await importer(in: montreal).preview(Data(HevyFixtures.csv.utf8)).duplicateCount == 2)
    }

    /// Entre l'aperçu et l'import, la même séance est arrivée d'un appareil d'un autre fuseau : l'import ne la double pas.
    @Test func aStalePreviewSkipsASessionImportedElsewhereMeanwhile() async throws {
        let text = csv(push(day: 3))
        let here = importer(in: paris)
        let preview = try await here.preview(Data(text.utf8))
        #expect(preview.newWorkouts.count == 1)
        try await run(text, in: montreal)
        let choices = Dictionary(uniqueKeysWithValues: preview.names.map { ($0.name, $0.choice) })
        #expect(try await here.run(preview, choices: choices, progress: { _ in }).importedSessions == 0)
        #expect(try await sessionCount() == 1)
    }
}
