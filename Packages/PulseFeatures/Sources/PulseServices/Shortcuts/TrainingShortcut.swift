import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Ce que Siri et l'app Raccourcis répondent sur l'entraînement (issue #153), sans ouvrir l'app : le 1RM estimé d'un exercice,
/// les records du mois et les séances de la semaine. Pur : les records et les séances sont lus avant l'appel. Le 1RM est celui
/// de l'app, estimé par Brzycki.
public enum TrainingShortcut {
    private static var appLocale: Locale { PulseLocale.current }
    /// Les records du mois nommés un à un, les plus récents d'abord.
    static let namedRecords = 3

    // MARK: - Exercice désigné

    /// Les exercices proposés pour une question : ceux qui ont un 1RM estimé, du plus récent au plus ancien, puis les autres
    /// exercices actifs par nom.
    public static func suggestions(records: [PersonalRecord], directory: ExerciseDirectory) -> [ExerciseInfo] {
        var latest: [ExerciseReference: Date] = [:]
        for record in records where record.kind == .estimatedOneRepMax {
            latest[record.exercise] = max(latest[record.exercise] ?? .distantPast, record.date)
        }
        let withEstimate = latest.sorted { $0.value > $1.value }.compactMap { directory.info($0.key) }
        let known = Set(withEstimate.map(\.reference))
        let others = directory.active.filter { !known.contains($0.reference) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return withEstimate + others
    }

    /// Les exercices proposés dont le nom contient la recherche, sans tenir compte des majuscules ni des accents. Une
    /// recherche vide rend tout.
    public static func matching(_ query: String, records: [PersonalRecord], directory: ExerciseDirectory) -> [ExerciseInfo] {
        let needle = fold(query)
        let all = suggestions(records: records, directory: directory)
        guard !needle.isEmpty else { return all }
        return all.filter { fold($0.name).contains(needle) }
    }

    // MARK: - Réponses

    /// « Développé couché à la barre : ton 1RM estimé est de 92,5 kg, le 20 novembre (formule de Brzycki). » : le meilleur
    /// 1RM estimé des records de l'exercice, et sa date.
    public static func oneRepMax(of exercise: ExerciseReference, name: String, records: [PersonalRecord],
                                 calendar: Calendar) -> String {
        guard let best = records.filter({ $0.exercise == exercise && $0.kind == .estimatedOneRepMax })
            .max(by: { ($0.value, $0.date) < ($1.value, $1.date) }) else {
            return String(localized: """
                Pas encore de 1RM estimé pour \(name) : il vient d'une série de 12 répétitions au plus avec une charge.
                """, bundle: .module)
        }
        let weight = PulseUnits.current.weight(best.value, maxFractionDigits: 1)
        let date = dateText(best.date, calendar: calendar)
        return String(localized: "\(name) : ton 1RM estimé est de \(weight), le \(date) (formule de Brzycki).", bundle: .module)
    }

    /// Les séances que lisent les records du mois de `now`, sans charger tout l'historique (#214) : celles du mois donnent les
    /// exercices, et les records d'un exercice ne dépendent que des séances qui le contiennent. Un exercice absent du mois n'y
    /// a aucun record : `monthRecords(sessions:…)` rend la même phrase sur ces séances que sur l'historique entier. Les deux
    /// lectures s'arrêtent avant `now`, comme la lecture de tout l'historique qu'elles remplacent (`[…, now)`) : une séance
    /// commencée à l'instant même n'était pas lue non plus, le `<= now` de `monthRecords` ne la voit donc jamais.
    public static func monthRecordSessions(in workouts: any WorkoutRepository, now: Date,
                                           calendar: Calendar) async throws -> [WorkoutSession] {
        guard let month = calendar.dateInterval(of: .month, for: now) else { return [] }
        let exercises = Set(try await workouts.sessions(from: month.start, to: now).flatMap { $0.sets.map(\.exercise) })
        guard !exercises.isEmpty else { return [] }
        return try await workouts.sessions(containing: exercises, from: .distantPast, to: now)
    }

    /// Les records du mois de `now`, recalculés sur `sessions` (tout l'historique, ou `monthRecordSessions`) comme le récap de
    /// fin de séance : voir `monthRecords(_:now:calendar:)`.
    public static func monthRecords(sessions: [WorkoutSession], loadKind: (ExerciseReference) -> LoadKind, now: Date,
                                    calendar: Calendar) -> String {
        let book = RecordBook.compute(sessions: sessions.filter { $0.startedAt <= now }, loadKind: loadKind, now: now)
        return monthRecords(book, now: now, calendar: calendar)
    }

    /// « 3 records ce mois-ci : Développé couché, 1RM estimé 92,5 kg ; Squat, charge max 120 kg. » : les records battus
    /// pendant le mois de `now`, les trois plus récents nommés. Comme le récap de fin de séance, seules comptent les séries qui
    /// battent un record déjà établi (`RecordBook.Result.recordSetIDs`) : la première séance d'un exercice fonde ses records
    /// (charge max, 1RM estimé) sans en battre aucun. Une série qui bat la charge max et le 1RM compte deux records, comme
    /// dans le récap.
    public static func monthRecords(_ book: RecordBook.Result, now: Date, calendar: Calendar) -> String {
        guard let month = calendar.dateInterval(of: .month, for: now) else { return noRecord }
        let recent = book.records
            .filter { record in record.setID.map(book.recordSetIDs.contains) == true }
            .filter { month.contains($0.date) && $0.date <= now }
            .sorted { ($0.date, $0.exerciseName) > ($1.date, $1.exerciseName) }
        guard !recent.isEmpty else { return noRecord }
        let named = recent.prefix(namedRecords).map(recordText).joined(separator: " ; ")
        if recent.count == 1 { return String(localized: "1 record ce mois-ci : \(named).", bundle: .module) }
        if recent.count <= namedRecords {
            return String(localized: "\(recent.count) records ce mois-ci : \(named).", bundle: .module)
        }
        return String(localized: "\(recent.count) records ce mois-ci, dont \(named).", bundle: .module)
    }

    /// La semaine de `now`, du lundi minuit au lundi suivant, comme le Planning, la série et le bilan de la semaine, quel que
    /// soit le premier jour de la semaine de la région (#281).
    public static func week(of now: Date, calendar: Calendar) -> DateInterval? {
        let start = WeekSchedule.weekStart(of: now, calendar: calendar)
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// « 3 séances cette semaine : 2 de musculation et 1 course. » : les séances terminées de la semaine de `now` (`week`).
    public static func weekSessions(_ sessions: [WorkoutSession], now: Date, calendar: Calendar) -> String {
        guard let week = week(of: now, calendar: calendar) else { return noSession }
        let done = sessions.filter { $0.status == .completed && week.contains($0.startedAt) && $0.startedAt <= now }
        let counts = SessionKind.allCases.map { kind in (kind, done.filter { $0.kind == kind }.count) }.filter { $0.1 > 0 }
        guard !done.isEmpty else { return noSession }
        if counts.count == 1, let (kind, count) = counts.first {
            return String(localized: "\(alone(kind, count: count)) cette semaine.", bundle: .module)
        }
        let parts = counts.map { part($0.0, count: $0.1) }
        let list = parts.dropLast().joined(separator: ", ") + String(localized: " et ", bundle: .module) + (parts.last ?? "")
        return String(localized: "\(done.count) séances cette semaine : \(list).", bundle: .module)
    }

    /// La réponse quand l'exercice d'un raccourci n'existe plus : supprimé, ou un identifiant illisible.
    public static var unknownExercise: String {
        String(localized: "Cet exercice n'est plus dans Pulse.", bundle: .module)
    }

    // MARK: - Morceaux

    private static var noRecord: String { String(localized: "Pas encore de record ce mois-ci.", bundle: .module) }
    private static var noSession: String { String(localized: "Pas encore de séance cette semaine.", bundle: .module) }

    /// « Squat, charge max 120 kg », « Développé couché, 8 répétitions à 80 kg ».
    private static func recordText(_ record: PersonalRecord) -> String {
        let units = PulseUnits.current
        switch record.kind {
        case .maxWeight:
            return String(localized: "\(record.exerciseName), charge max \(units.weight(record.value, maxFractionDigits: 2))",
                          bundle: .module)
        case .estimatedOneRepMax:
            return String(localized: "\(record.exerciseName), 1RM estimé \(units.weight(record.value, maxFractionDigits: 1))",
                          bundle: .module)
        case .repsAtWeight:
            let reps = Int(record.value)
            let weight = units.weight(record.weightKg ?? 0, maxFractionDigits: 2)
            return reps == 1
                ? String(localized: "\(record.exerciseName), 1 répétition à \(weight)", bundle: .module)
                : String(localized: "\(record.exerciseName), \(reps) répétitions à \(weight)", bundle: .module)
        }
    }

    /// Une sorte de séance dans une liste : « 2 de musculation », « 1 course », « 2 sorties vélo ».
    private static func part(_ kind: SessionKind, count: Int) -> String {
        switch (kind, count) {
        case (.strength, _): String(localized: "\(count) de musculation", bundle: .module)
        case (.run, 1): String(localized: "1 course", bundle: .module)
        case (.run, _): String(localized: "\(count) courses", bundle: .module)
        case (.ride, 1): String(localized: "1 sortie vélo", bundle: .module)
        case (.ride, _): String(localized: "\(count) sorties vélo", bundle: .module)
        }
    }

    /// Une seule sorte de séance : « 1 séance de musculation », « 2 courses ».
    private static func alone(_ kind: SessionKind, count: Int) -> String {
        switch (kind, count) {
        case (.strength, 1): String(localized: "1 séance de musculation", bundle: .module)
        case (.strength, _): String(localized: "\(count) séances de musculation", bundle: .module)
        case (.run, _), (.ride, _): part(kind, count: count)
        }
    }

    /// « 20 novembre ».
    private static func dateText(_ date: Date, calendar: Calendar) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: appLocale, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.day().month(.wide))
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: appLocale)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension ExerciseReference {
    /// L'identifiant d'un exercice pour Siri et Raccourcis : « content:bench-press-barbell », « user:<UUID> ».
    var shortcutID: String {
        switch self {
        case .content(let id): "content:\(id)"
        case .user(let id): "user:\(id.uuidString)"
        }
    }

    /// L'exercice d'un identifiant `shortcutID` ; `nil` s'il n'en est pas un.
    init?(shortcutID: String) {
        if shortcutID.hasPrefix("content:") {
            self = .content(id: String(shortcutID.dropFirst("content:".count)))
        } else if shortcutID.hasPrefix("user:"), let id = UUID(uuidString: String(shortcutID.dropFirst("user:".count))) {
            self = .user(id: id)
        } else {
            return nil
        }
    }
}
