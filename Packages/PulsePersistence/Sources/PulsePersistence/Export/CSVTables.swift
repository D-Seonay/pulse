import Foundation
import PulseDomain

/// Une table CSV : en-tête et lignes.
public struct CSVTable: Equatable, Sendable {
    public var header: [String]
    public var rows: [[String?]]
}

/// Une colonne : nom snake_case et extraction de la valeur d'un élément.
struct CSVColumn<T>: Sendable {
    let name: String
    let value: @Sendable (T, CSVFormat) -> String?
}

/// Formats partagés par toutes les colonnes : dates ISO 8601 avec décalage, nombres avec point.
/// Le formateur n'est plus modifié après l'init, d'où `@unchecked Sendable`.
struct CSVFormat: @unchecked Sendable {
    private let dates: ISO8601DateFormatter

    init(timeZone: TimeZone) {
        dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime]
        dates.timeZone = timeZone
    }

    func date(_ value: Date?) -> String? { value.map { dates.string(from: $0) } }
    func uuid(_ value: UUID?) -> String? { value?.uuidString }
    /// Sans « .0 » inutile : 80, 2.5, 1.25.
    func num(_ value: Double?) -> String? { value.map(Self.plain) }
    func int(_ value: Int?) -> String? { value.map { String($0) } }
    func bool(_ value: Bool) -> String { value ? "true" : "false" }
    func raw<E: RawRepresentable>(_ value: E?) -> String? where E.RawValue == String { value?.rawValue }
    func list<E: RawRepresentable>(_ values: [E]) -> String where E.RawValue == String { values.map(\.rawValue).joined(separator: "|") }
    func doubles(_ values: [Double]) -> String { values.map(Self.plain).joined(separator: "|") }
    /// One break per item, "reason/first day/last day": "illness/2026-12-21T00:00:00+01:00/2026-12-27T00:00:00+01:00|…".
    func breaks(_ values: [TrainingBreak]) -> String {
        values.map { [$0.reason.rawValue, dates.string(from: $0.firstDay), dates.string(from: $0.lastDay)].joined(separator: "/") }
            .joined(separator: "|")
    }
    /// Une valeur absente reste une case vide : « 400||401 ».
    func doubles(_ values: [Double?]) -> String { values.map { $0.map(Self.plain) ?? "" }.joined(separator: "|") }

    private static func plain(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int(value)) : String(value)
    }

    func json<E: Encodable>(_ value: E) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(dates.string(from: date))
        }
        let data = logger.attempt("Export CSV : valeur JSON non encodée") { try encoder.encode(value) }
        return data.flatMap { String(bytes: $0, encoding: .utf8) }
    }

    func calibration(_ state: CalibrationState) -> String {
        switch state {
        case .ready: "ready"
        case .calibrating(let nights): "calibrating:\(nights)"
        }
    }
}

/// Les 19 tables de l'export CSV (spec M2 §6.2, plus le tracé des courses en V2a, les photos de séance en V2b, le journal du soir
/// et les douleurs en cours d'année).
public enum CSVTables {
    /// `photoFiles` : le chemin écrit de chaque photo dans l'archive ; sans lui, le nom calculé à partir de la photo.
    public static func tables(from document: ExportDocument, timeZone: TimeZone,
                              photoFiles: [UUID: String] = [:]) -> [StoreTable: CSVTable] {
        let format = CSVFormat(timeZone: timeZone)
        let days = document.programs.flatMap { program in program.days.map { (program.id, $0) } }
        let exercises = days.flatMap { _, day in day.exercises.map { (day.id, $0) } }
        let sets = document.workoutSessions.flatMap { session in session.sets.map { (session.id, $0) } }
        return [
            .profile: table(document.profile.map { [$0] } ?? [], CSVColumns.profile, format),
            .programs: table(document.programs, CSVColumns.programs, format),
            .routineDays: table(days, CSVColumns.routineDays, format),
            .routineExercises: table(exercises, CSVColumns.routineExercises, format),
            .userExercises: table(document.userExercises, CSVColumns.userExercises, format),
            .exerciseSettings: table(document.exerciseSettings, CSVColumns.exerciseSettings, format),
            .workoutSessions: table(document.workoutSessions, CSVColumns.workoutSessions, format),
            .workoutSets: table(sets, CSVColumns.workoutSets, format),
            .runTracks: table(document.runTracks, CSVColumns.runTracks, format),
            .sessionPhotos: table(document.sessionPhotos, CSVColumns.sessionPhotos(timeZone: timeZone, files: photoFiles), format),
            .scheduledDays: table(document.scheduledDays, CSVColumns.scheduledDays, format),
            .dailyRecoveries: table(document.dailyRecoveries, CSVColumns.dailyRecoveries, format),
            .checkIns: table(document.checkIns, CSVColumns.checkIns, format),
            .journalEntries: table(document.journalEntries, CSVColumns.journalEntries, format),
            .painEpisodes: table(document.painEpisodes, CSVColumns.painEpisodes, format),
            .supplements: table(document.supplements, CSVColumns.supplements, format),
            .supplementIntakes: table(document.supplementIntakes, CSVColumns.supplementIntakes, format),
            .bodyMeasurements: table(document.bodyMeasurements, CSVColumns.bodyMeasurements, format),
            .personalRecords: table(document.personalRecords, CSVColumns.personalRecords, format)
        ]
    }

    /// Une ligne par fichier : contenu, unités, version. L'en-tête et les descriptions suivent la langue de l'app (#269) ; les
    /// noms de fichiers et de colonnes, lus par les tableurs et les scripts, ne changent jamais.
    public static func readme(for document: ExportDocument) -> String {
        let exportedAt = ISO8601DateFormatter().string(from: document.exportedAt)
        var lines = [
            String(localized: """
                Export Pulse \(document.appVersion), format \(document.format) v\(document.formatVersion), \
                schéma \(document.schemaVersion),
                """, bundle: .module),
            String(localized: "contenu \(document.contentVersion), exporté le \(exportedAt).", bundle: .module),
            String(localized: """
                Unités : poids en kg, distances en m, durées en minutes, repos en secondes. Dates ISO 8601 avec décalage horaire.
                """, bundle: .module),
            String(localized: "Listes jointes par | ; structures en JSON dans la cellule ; cellule vide = absent.", bundle: .module),
            ""
        ]
        lines += StoreTable.exported.map { table in
            let file = "\(table.fileName).csv"
            return String(localized: "\(file) : \(description(of: table))", bundle: .module,
                          comment: "Une ligne du README de l'export : le fichier, puis ce qu'il contient")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func table<T>(_ items: [T], _ columns: [CSVColumn<T>], _ format: CSVFormat) -> CSVTable {
        CSVTable(header: columns.map(\.name), rows: items.map { item in columns.map { $0.value(item, format) } })
    }

    // swiftlint:disable:next cyclomatic_complexity
    private static func description(of table: StoreTable) -> String {
        switch table {
        case .profile: String(localized: "profil et préférences", bundle: .module)
        case .programs: String(localized: "programmes de l'utilisateur", bundle: .module)
        case .routineDays: String(localized: "jours de chaque programme (fractionné guidé en JSON)", bundle: .module)
        case .routineExercises: String(localized: "exercices de chaque jour", bundle: .module)
        case .userExercises: String(localized: "exercices créés par l'utilisateur", bundle: .module)
        case .exerciseSettings:
            String(localized: "réglages par exercice (incrément, échauffement, barre, RPE, progression, objectif à long terme, favori)",
                   bundle: .module)
        case .workoutSessions: String(localized: "séances (musculation Pulse, courses et vélos importés)", bundle: .module)
        case .workoutSets: String(localized: "séries de chaque séance", bundle: .module)
        case .runTracks:
            String(localized: """
                tracé des courses Pulse : temps par km (secondes, joints par |), dénivelé positif, rang, temps et distance de chaque \
                effort d'un fractionné guidé (joints par |, distance vide sans localisation), nombre de points
                """, bundle: .module)
        case .sessionPhotos:
            String(localized: "photos des séances : une ligne par photo, le fichier est dans le dossier photos/ de l'archive",
                   bundle: .module)
        case .scheduledDays: String(localized: "semaine datée : séances placées, déplacées, validées", bundle: .module)
        case .dailyRecoveries:
            String(localized: """
                score de récupération par jour ; heures d'endormissement et de réveil des 60 dernières nuits, lues dans Apple Santé \
                au moment de l'export
                """, bundle: .module)
        case .checkIns: String(localized: "check-ins du matin", bundle: .module)
        case .journalEntries: String(localized: "journal du soir : tags (joints par |) et note, un jour par ligne", bundle: .module)
        case .painEpisodes:
            String(localized: "douleurs signalées en cours d'année : zone, intensité, début, dernière question, guérison",
                   bundle: .module)
        case .supplements: String(localized: "compléments", bundle: .module)
        case .supplementIntakes: String(localized: "prises de compléments", bundle: .module)
        case .bodyMeasurements: String(localized: "poids et masse grasse", bundle: .module)
        case .personalRecords: String(localized: "records personnels", bundle: .module)
        case .cachedHealthSamples, .healthQueryAnchors, .activeSessionSnapshots, .runDrafts, .runHealthSummaries:
            String(localized: "table locale, non exportée", bundle: .module)
        }
    }
}
