import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// Where the import flow stands (spec M4 §13.3).
public enum HevyImportStep: Equatable, Sendable {
    /// The explanation and the choice of the file.
    case intro
    /// The file is being analyzed.
    case reading
    /// The summary of what the file contains.
    case summary
    /// The mapping between the Hevy names and the Pulse exercises.
    case mapping
    /// The import is running; `progress` goes from 0 to 1.
    case importing(progress: Double)
    case done(HevyImportResult)
    /// The message (in French) of what failed.
    case failed(String)
}

/// The Hevy history import flow: reading the file, summary, mapping of exercise names, then import.
/// Every name in the preview always has a choice (the import's proposal, editable): the import is never blocked.
/// A custom exercise saved from the form becomes the `.user` choice of the name: it then already exists, and a new import
/// reuses it without recreating it.
@MainActor
@Observable
public final class HevyImportModel {
    public private(set) var step = HevyImportStep.intro
    public private(set) var preview: HevyImportPreview?
    public private(set) var choices: [String: HevyMappingChoice] = [:]

    private var reviewed: Set<String> = []
    private var createdByForm: [String: UserExercise] = [:]
    private var userExercises: [UserExercise] = []

    @ObservationIgnored private let environment: TrainEnvironment

    public init(environment: TrainEnvironment) {
        self.environment = environment
    }

    /// True when the summary or the mapping is displayed and the export contains new sessions.
    public var canImport: Bool {
        guard step == .summary || step == .mapping, let preview else { return false }
        return !preview.newWorkouts.isEmpty
    }

    /// The names whose exercise is a guessed draft that the user has not opened yet. Information only: the default
    /// choice stays valid and nothing is blocked.
    public var unresolvedCount: Int {
        names.filter { needsReview($0.name) }.count
    }

    /// The sure matches of the name table, as long as they are not ignored.
    public var sureNames: [HevyNameSummary] {
        names.filter { $0.isSure && !isIgnored($0.name) }
    }

    /// The other names, to check or to choose.
    public var toChooseNames: [HevyNameSummary] {
        names.filter { !$0.isSure && !isIgnored($0.name) }
    }

    public var ignoredNames: [HevyNameSummary] {
        names.filter { isIgnored($0.name) }
    }

    /// « du 3 sept. 2026 au 26 oct. 2026 »; `nil` without a new session.
    public var periodText: String? {
        guard let period = preview?.period else { return nil }
        let (first, last) = (dayText(period.lowerBound), dayText(period.upperBound))
        return first == last ? first : String(localized: "du \(first) au \(last)", bundle: .module)
    }

    /// « du 3 septembre 2026 au 26 octobre 2026 »: the period written out in full, for VoiceOver; `nil` without a new session.
    public var periodSpokenText: String? {
        guard let period = preview?.period else { return nil }
        return TrainText.spokenPeriod(from: spokenDayText(period.lowerBound), to: spokenDayText(period.upperBound))
    }

    /// What the summary adds under the figures: cardio-only sessions left aside, then why there is nothing to
    /// import, or that the cardio of the imported sessions is offered as « Ignoré ».
    public var summaryNotes: [String] {
        guard let preview else { return [] }
        var notes = [Self.cardioOnlyNote(preview.cardioOnlyWorkoutCount)].compactMap(\.self)
        if preview.newWorkouts.isEmpty {
            notes.append(preview.duplicateCount > 0
                ? String(localized: "Toutes les séances de ce fichier sont déjà dans Pulse : il n'y a rien à ajouter.", bundle: .module)
                : String(localized: "Ce fichier ne contient aucune séance de musculation à importer.", bundle: .module))
        } else if preview.cardioSetCount > 0 {
            notes.append(String(localized: "Le cardio est proposé en « Ignoré » à l'étape suivante, où tu peux le changer.",
                                bundle: .module))
        }
        return notes
    }

    /// « Import terminé : 42 séances importées »: what VoiceOver announces when the recap is displayed.
    public static func doneAnnouncement(for result: HevyImportResult) -> String {
        String(localized: "Import terminé : \(TrainText.importedSessions(result.importedSessions))", bundle: .module)
    }

    /// The announcement of the recap when the import is done; `nil` otherwise.
    public var doneAnnouncement: String? {
        guard case .done(let result) = step else { return nil }
        return Self.doneAnnouncement(for: result)
    }

    /// The failure message when the import or the read failed; `nil` otherwise.
    public var failureAnnouncement: String? {
        guard case .failed(let message) = step else { return nil }
        return message
    }

    /// What the recap says about the sessions not imported: nothing is dropped without a word (spec M4 §13.2).
    public static func resultNotes(for result: HevyImportResult) -> [String] {
        let skipped = result.skippedSessions == 0 ? nil : result.skippedSessions == 1
            ? String(localized: "1 séance sans exercice retenu non importée", bundle: .module)
            : String(localized: "\(result.skippedSessions) séances sans exercice retenu non importées", bundle: .module)
        return [cardioOnlyNote(result.cardioOnlySessions), skipped].compactMap(\.self)
    }

    private static func cardioOnlyNote(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: String(localized: "1 séance de cardio seul non importée", bundle: .module)
        default: String(localized: "\(count) séances de cardio seul non importées", bundle: .module)
        }
    }

    // MARK: - Reading

    /// Analyzes the export `data`: the summary is displayed, with the proposed choices; otherwise, the failure says why.
    public func read(_ data: Data) async {
        step = .reading
        preview = nil
        choices = [:]
        reviewed = []
        createdByForm = [:]
        do {
            let preview = try await environment.importer.preview(data)
            userExercises = (try? await environment.userExercises.all(includeArchived: true)) ?? []
            choices = Dictionary(preview.names.map { ($0.name, $0.choice) }, uniquingKeysWith: { first, _ in first })
            self.preview = preview
            step = .summary
        } catch {
            step = .failed(message(for: error))
        }
    }

    /// The chosen file could not be opened.
    public func readingFailed() {
        preview = nil
        step = .failed(String(localized: "Pulse n'a pas pu lire ce fichier.", bundle: .module))
    }

    /// Goes back to the choice of the file.
    public func restart() {
        preview = nil
        choices = [:]
        step = .intro
    }

    public func showMapping() {
        guard preview != nil else { return }
        step = .mapping
    }

    public func showSummary() {
        guard preview != nil else { return }
        step = .summary
    }

    // MARK: - Mapping

    public func choose(_ choice: HevyMappingChoice, for name: String) {
        guard choices[name] != nil else { return }
        choices[name] = choice
    }

    /// The Pulse exercise `reference`, chosen from the library, becomes the choice for the name.
    public func choose(reference: ExerciseReference, for name: String) async {
        userExercises = (try? await environment.userExercises.all(includeArchived: true)) ?? userExercises
        switch reference {
        case .content(let id): choose(.content(id: id), for: name)
        case .user(let id): choose(.user(id: id), for: name)
        }
    }

    /// Takes back the import's proposal for `name`.
    public func restoreProposal(for name: String) {
        guard let proposal = preview?.names.first(where: { $0.name == name })?.choice else { return }
        choices[name] = proposal
    }

    /// The draft of `name` has been opened: it is no longer « à vérifier ».
    public func markReviewed(_ name: String) {
        reviewed.insert(name)
    }

    public func needsReview(_ name: String) -> Bool {
        guard case .create(let draft)? = choices[name] else { return false }
        return draft.needsReview && !reviewed.contains(name)
    }

    /// The custom exercise form of `name`: the exercise already created from this name if there is one, otherwise the draft in progress
    /// (or guessed), to review.
    public func customExerciseModel(for name: String) -> CustomExerciseModel {
        if let exercise = createdByForm[name] {
            return CustomExerciseModel(environment: environment, draft: nil, editing: exercise)
        }
        var draft = HevyNameGuesser.draft(for: name)
        if case .create(let current)? = choices[name] { draft = current }
        return CustomExerciseModel(environment: environment, draft: draft, editing: nil)
    }

    /// The custom exercise `exercise`, saved from the form, becomes the choice of `name`.
    public func didCreate(_ exercise: UserExercise, for name: String) {
        createdByForm[name] = exercise
        userExercises.removeAll { $0.id == exercise.id }
        userExercises.append(exercise)
        choose(.user(id: exercise.id), for: name)
    }

    /// The library in single-choice mode, to match a Pulse exercise to a name.
    public func libraryModel() -> LibraryModel {
        LibraryModel(environment: environment, mode: .pick(multiple: false))
    }

    /// What `name` becomes, in French: the name of the Pulse exercise, « Créer … » or « Ignoré ».
    public func label(for name: String) -> String {
        let directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
        switch choices[name] {
        case .content(let id)?: return directory.name(of: .content(id: id), fallback: name)
        case .user(let id)?: return directory.name(of: .user(id: id), fallback: name)
        case .create(let draft)?: return String(localized: "Créer « \(draft.name) »", bundle: .module)
        case .ignore?: return String(localized: "Ignoré", bundle: .module)
        case nil: return ""
        }
    }

    // MARK: - Import

    /// Starts the import and follows its progress. No effect when `canImport` is false.
    public func start() async {
        guard canImport, let preview else { return }
        step = .importing(progress: 0)
        let report: @Sendable (Double) -> Void = { [weak self] value in
            Task { @MainActor in self?.report(value) }
        }
        do {
            let result = try await environment.importer.run(preview, choices: choices, progress: report)
            step = .done(HevyImportResult(importedSessions: result.importedSessions,
                                          createdExercises: result.createdExercises + createdByFormInUse,
                                          records: result.records, skippedSessions: result.skippedSessions,
                                          cardioOnlySessions: result.cardioOnlySessions))
        } catch {
            step = .failed(message(for: error))
        }
        // The imported sessions (even partly, if the import stopped on the way) change Today, the stats and the profile.
        environment.onDataChanged()
    }

    /// The message to show for `error`.
    public func message(for error: any Error) -> String {
        switch error as? HevyImportError {
        case .notHevyExport?:
            String(localized: "Ce fichier n'est pas un export de séances Hevy.", bundle: .module)
        case .empty?:
            String(localized: "Ce fichier ne contient aucune séance.", bundle: .module)
        case .invalidDate(let line)?:
            String(localized: "La date de la ligne \(String(line)) du fichier est illisible.", bundle: .module)
        case .invalidRow(let line)?:
            String(localized: "La ligne \(String(line)) du fichier est illisible.", bundle: .module)
        case nil:
            String(localized: "Pulse n'a pas pu importer les séances. Réessaie.", bundle: .module)
        }
    }

    // MARK: - Internal

    private var names: [HevyNameSummary] {
        preview?.names ?? []
    }

    private func isIgnored(_ name: String) -> Bool {
        choices[name] == .ignore
    }

    /// The exercises created from the form that the import still uses.
    private var createdByFormInUse: Int {
        createdByForm.filter { choices[$0.key] == .user(id: $0.value.id) }.count
    }

    private func report(_ value: Double) {
        guard case .importing(let current) = step else { return }
        step = .importing(progress: max(current, min(value, 1)))
    }

    private func dayText(_ date: Date) -> String {
        environment.text(of: date) { $0.day().month(.abbreviated).year() }
    }

    private func spokenDayText(_ date: Date) -> String {
        environment.text(of: date) { $0.day().month(.wide).year() }
    }
}
