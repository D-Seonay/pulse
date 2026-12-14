import AppIntents
import Foundation
import PulseDomain
import PulseServices

/// Un exercice de Pulse, pour Siri et l'app Raccourcis : son nom suffit à le désigner (« mon 1RM au développé couché »).
struct ExerciseEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Exercice"
    static let defaultQuery = ExerciseEntityQuery()

    /// `ExerciseReference.shortcutID` : « content:bench-press-barbell », « user:<UUID> ».
    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    init(_ info: ExerciseInfo) {
        self.init(id: info.reference.shortcutID, name: info.name)
    }
}

/// Les exercices proposés et cherchés : ceux qui ont un 1RM estimé d'abord (`TrainingShortcut.suggestions`), puis les autres
/// exercices actifs par nom.
struct ExerciseEntityQuery: EntityStringQuery {
    @Dependency private var dependencies: AppDependencies

    /// Archivés compris : un raccourci enregistré avant l'archivage d'un exercice perso se résout encore.
    func entities(for identifiers: [String]) async throws -> [ExerciseEntity] {
        let directory = try await directory()
        return identifiers.compactMap { ExerciseReference(shortcutID: $0).flatMap(directory.info) }.map(ExerciseEntity.init)
    }

    func suggestedEntities() async throws -> [ExerciseEntity] {
        TrainingShortcut.suggestions(records: try await records(), directory: try await directory()).map(ExerciseEntity.init)
    }

    func entities(matching string: String) async throws -> [ExerciseEntity] {
        TrainingShortcut.matching(string, records: try await records(), directory: try await directory())
            .map(ExerciseEntity.init)
    }

    private func directory() async throws -> ExerciseDirectory {
        try dependencies.requireStorage()
        return ExerciseDirectory(library: dependencies.content,
                                 userExercises: try await dependencies.userExercises.all(includeArchived: true))
    }

    private func records() async throws -> [PersonalRecord] {
        try await dependencies.personalRecords.records(for: nil)
    }
}

/// « Quel est mon 1RM au squat ? » : dit le meilleur 1RM estimé (Brzycki) de l'exercice et sa date, lus dans les records de
/// Pulse, sans ouvrir l'app. Demande le déverrouillage, comme le score.
struct OneRepMaxIntent: AppIntent {
    static let title: LocalizedStringResource = "1RM estimé"
    static let description = IntentDescription("Dit ton 1RM estimé sur un exercice, d'après tes records dans Pulse.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Exercice", requestValueDialog: IntentDialog("Pour quel exercice ?"))
    var exercise: ExerciseEntity

    @Dependency private var dependencies: AppDependencies

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let refusal = dependencies.storageRefusal { return .result(dialog: IntentDialog("\(refusal)")) }
        let records = try await dependencies.personalRecords.records(for: nil)
        let reply = ExerciseReference(shortcutID: exercise.id).map {
            TrainingShortcut.oneRepMax(of: $0, name: exercise.name, records: records, calendar: dependencies.calendar)
        } ?? TrainingShortcut.unknownExercise
        return .result(dialog: IntentDialog("\(reply)"))
    }
}

/// « Mes records du mois » : compte les records battus depuis le début du mois et nomme les plus récents. Les records sont
/// recalculés sur tout l'historique des exercices du mois, comme le récap de fin de séance : un premier essai n'en bat aucun.
struct MonthRecordsIntent: AppIntent {
    static let title: LocalizedStringResource = "Records du mois"
    static let description = IntentDescription("Dit les records battus ce mois-ci dans Pulse.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var dependencies: AppDependencies

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let refusal = dependencies.storageRefusal { return .result(dialog: IntentDialog("\(refusal)")) }
        let now = dependencies.now()
        let sessions = try await TrainingShortcut.monthRecordSessions(in: dependencies.workouts, now: now,
                                                                      calendar: dependencies.calendar)
        let directory = ExerciseDirectory(library: dependencies.content,
                                          userExercises: try await dependencies.userExercises.all(includeArchived: true))
        let reply = TrainingShortcut.monthRecords(sessions: sessions, loadKind: directory.loadKind(of:), now: now,
                                                  calendar: dependencies.calendar)
        return .result(dialog: IntentDialog("\(reply)"))
    }
}

/// « Combien de séances cette semaine ? » : compte les séances terminées de la semaine, musculation, courses et vélo.
struct WeekSessionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Séances de la semaine"
    static let description = IntentDescription("Dit combien de séances tu as faites cette semaine.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var dependencies: AppDependencies

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if let refusal = dependencies.storageRefusal { return .result(dialog: IntentDialog("\(refusal)")) }
        let now = dependencies.now()
        let calendar = dependencies.calendar
        let week = TrainingShortcut.week(of: now, calendar: calendar)
        let sessions = try await dependencies.workouts.sessions(from: week?.start ?? now, to: week?.end ?? now)
        let reply = TrainingShortcut.weekSessions(sessions, now: now, calendar: calendar)
        return .result(dialog: IntentDialog("\(reply)"))
    }
}
