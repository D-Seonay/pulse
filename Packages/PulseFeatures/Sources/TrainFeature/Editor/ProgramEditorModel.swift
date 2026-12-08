import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// Ce qui empêche une modification de programme.
public enum ProgramEditorError: Error, Equatable, Sendable {
    /// Aucun programme actif à modifier.
    case noProgram
    /// Pas de profil : le programme actif s'y inscrit.
    case noProfile
    case unknownTemplate
    case unknownProgram
}

/// L'éditeur de programme (spec M4 §11.1) : le programme actif, ses routines, sa semaine type, les autres programmes et les
/// modèles. Chaque modification est enregistrée tout de suite ; celles qui échouent lèvent une erreur et laissent l'état d'avant.
@MainActor
@Observable
public final class ProgramEditorModel {
    static let defaultProgramName = String(localized: "Mon programme", bundle: .module)

    /// Le programme actif, `nil` sans programme actif.
    public private(set) var program: Program?
    /// Les autres programmes non archivés, qu'on peut rendre actifs.
    public private(set) var otherPrograms: [Program] = []
    public let templates: [ProgramTemplate]
    public private(set) var errorMessage: String?
    /// Les règles anti-interférence que le profil a désactivées (spec M6 §9).
    public private(set) var disabledRules: [AntiInterferenceRule] = []

    @ObservationIgnored private let environment: TrainEnvironment

    public init(environment: TrainEnvironment) {
        self.environment = environment
        templates = environment.library.programTemplates
    }

    /// Relit le profil et les programmes. Si une lecture échoue, l'éditeur garde son dernier état et affiche une erreur.
    public func load() async {
        do {
            try await reload()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes programmes.", bundle: .module)
        }
    }

    // MARK: - Programme actif

    public func rename(_ name: String) async throws {
        try await update { ProgramEditor.rename($0, to: name, now: $1) }
    }

    /// Place la routine ou la course `dayID` (ou un repos, si `nil`) sur `weekday`.
    public func assign(_ dayID: UUID?, to weekday: Weekday) async throws {
        try await update { ProgramEditor.assign(dayID, to: weekday, in: $0, now: $1) }
    }

    /// Ajoute une routine vide en fin de programme et rend son identifiant.
    @discardableResult
    public func addRoutine(named name: String) async throws -> UUID {
        var added: UUID?
        try await update { current, now in
            let result = ProgramEditor.addDay(named: name, exercises: [], to: current, now: now)
            added = result.dayID
            return result.program
        }
        guard let added else { throw ProgramEditorError.noProgram }
        return added
    }

    /// Ajoute une course en fin de programme, prête à courir (une sortie facile de 30 min), et rend son identifiant.
    @discardableResult
    public func addRun() async throws -> UUID {
        var added: UUID?
        try await update { current, now in
            let result = ProgramEditor.addRunDay(to: current, now: now)
            added = result.dayID
            return result.program
        }
        guard let added else { throw ProgramEditorError.noProgram }
        return added
    }

    /// Copie la routine ou la course en fin de programme, nommée « … (copie) ».
    public func duplicate(_ dayID: UUID) async throws {
        try await update { ProgramEditor.duplicateDay(id: dayID, in: $0, now: $1) }
    }

    /// Retire la routine ou la course du programme et de la semaine type.
    public func remove(_ dayID: UUID) async throws {
        try await update { ProgramEditor.removeDay(id: dayID, from: $0, now: $1) }
    }

    // MARK: - Bloc

    /// La durée proposée pour un nouveau bloc.
    public static let defaultBlockWeeks = 6

    /// Les lundis où un bloc peut commencer : celui de la semaine en cours, puis les huit suivants.
    public var blockStartChoices: [Date] {
        let calendar = environment.calendar
        let monday = TrainingBlock.monday(of: environment.now(), calendar: calendar)
        return (0...8).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: monday) }
    }

    /// Le lundi proposé pour un nouveau bloc : le lundi prochain.
    public var defaultBlockStart: Date {
        TrainingBlock.nextMonday(after: environment.now(), calendar: environment.calendar)
    }

    /// Le premier lundi du bloc du programme actif, en date ; `nil` sans bloc.
    public var blockStart: Date? {
        program?.block?.start(calendar: environment.calendar)
    }

    /// La semaine du bloc en cours aujourd'hui ; `nil` sans bloc, avant son début ou après sa fin.
    public var currentBlockWeek: BlockWeek? {
        guard case .running(let week)? = program?.block?.position(on: environment.now(), calendar: environment.calendar) else {
            return nil
        }
        return week
    }

    /// Organise le programme actif en bloc de `weeks` semaines (4 à 8) commençant la semaine de `start` (son lundi).
    public func setBlock(weeks: Int, start: Date) async throws {
        let block = TrainingBlock(weeks: weeks, startingWeekOf: start, calendar: environment.calendar)
        try await update { ProgramEditor.setBlock(block, in: $0, now: $1) }
    }

    /// « lundi 14 décembre ».
    public func mondayText(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.wide).day().month(.wide) }
    }

    /// « 6 semaines, dès le lundi 14 décembre » ; nul sans bloc.
    public var blockSummary: String? {
        guard let block = program?.block, let start = blockStart else { return nil }
        let day = mondayText(start)
        return String(localized: "\(BlockText.duration(weeks: block.weeks)), dès le \(day)", bundle: .module)
    }

    /// Où en est le bloc : « Semaine 3 / 6 · Accumulation », « Pas encore commencé », « Terminé ».
    public var blockDetail: String {
        switch program?.block?.position(on: environment.now(), calendar: environment.calendar) {
        case .running(let week): BlockText.weekLine(week)
        case .upcoming: String(localized: "Pas encore commencé", bundle: .module)
        case .finished: String(localized: "Terminé : choisis un nouveau début pour en relancer un", bundle: .module)
        case nil: ""
        }
    }

    /// « 4 semaines d'accumulation, 1 d'intensification (RPE visé + 0,5), 1 de décharge (volume −40 %, charges −10 %). »
    public static func phasesText(weeks: Int) -> String {
        let accumulation = TrainingBlock.clamped(weeks) - 2
        return String(localized: """
            \(accumulation) semaines d'accumulation, 1 d'intensification (RPE visé + 0,5), 1 de décharge (volume −40 %, charges \
            −10 %). Ensuite, le bloc s'arrête : tu choisis d'en relancer un.
            """, bundle: .module)
    }

    /// Retire le bloc : la progression avance de nouveau séance par séance.
    public func removeBlock() async throws {
        try await update { ProgramEditor.setBlock(nil, in: $0, now: $1) }
    }

    // MARK: - Règles anti-interférence

    /// Active ou désactive une règle anti-interférence. Elle s'applique, ou ses déplacements à venir disparaissent, au prochain
    /// passage du jour.
    public func setRule(_ rule: AntiInterferenceRule, enabled: Bool) async throws {
        let now = environment.now()
        let result = try await environment.profiles.update { profile in
            profile.setRule(rule, enabled: enabled)
            profile.updatedAt = now
        }
        guard let result else { throw ProgramEditorError.noProfile }
        disabledRules = result.after.antiInterferenceRulesDisabled
    }

    // MARK: - Programmes

    /// Rend `programID` actif. Un programme inconnu ou archivé est refusé.
    public func activate(_ programID: UUID) async throws {
        _ = try await requireProfile()
        guard let target = try await environment.programs.program(id: programID), !target.isArchived else {
            throw ProgramEditorError.unknownProgram
        }
        try await makeActive(target.id)
        try await reload()
    }

    /// Copie le modèle `templateID`, adapté au matériel, aux zones douloureuses et aux jours de repos du profil, puis le rend actif.
    public func adopt(_ templateID: String) async throws {
        let profile = try await requireProfile()
        guard let template = environment.library.programTemplate(id: templateID) else { throw ProgramEditorError.unknownTemplate }
        let adopted = ProgramAdopter(library: environment.library).adopt(
            template, equipment: profile.equipmentAccess, painAreas: profile.painAreas,
            restWeekdays: profile.restWeekdays, now: environment.now())
        try await environment.programs.save(adopted)
        try await makeActive(adopted.id)
        try await reload()
    }

    /// Crée un programme vide, nommé « Mon programme » si `name` est vide, puis le rend actif.
    public func createEmpty(named name: String) async throws {
        _ = try await requireProfile()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = ProgramEditor.emptyProgram(name: trimmed.isEmpty ? Self.defaultProgramName : trimmed, now: environment.now())
        try await environment.programs.save(created)
        try await makeActive(created.id)
        try await reload()
    }

    /// Archive le programme. S'il était actif, plus aucun programme ne l'est : on en choisit un autre ensuite.
    public func archive(_ programID: UUID) async throws {
        guard var target = try await environment.programs.program(id: programID) else { throw ProgramEditorError.unknownProgram }
        let now = environment.now()
        target.isArchived = true
        target.updatedAt = now
        try await environment.programs.save(target)
        try await environment.profiles.update { profile in
            guard profile.activeProgramID == programID else { return }
            profile.activeProgramID = nil
            profile.updatedAt = now
        }
        try await reload()
    }

    // MARK: - Interne

    private func requireProfile() async throws -> UserProfile {
        guard let profile = try await environment.profiles.load() else { throw ProgramEditorError.noProfile }
        return profile
    }

    /// Ne touche que le programme actif du profil : une autre écriture du profil pendant l'adoption est conservée.
    private func makeActive(_ programID: UUID) async throws {
        let now = environment.now()
        let result = try await environment.profiles.update { profile in
            profile.activeProgramID = programID
            profile.updatedAt = now
        }
        if result == nil { throw ProgramEditorError.noProfile }
    }

    private func reload() async throws {
        let profile = try await environment.profiles.load()
        let activeID = profile?.activeProgramID
        disabledRules = profile?.antiInterferenceRulesDisabled ?? []
        let all = try await environment.programs.programs(includeArchived: false)
        if let activeID {
            program = try await environment.programs.program(id: activeID)
        } else {
            program = nil
        }
        otherPrograms = all.filter { $0.id != activeID }
    }

    /// Applique `change` au programme actif et l'enregistre. L'état change avant l'écriture, pour que deux modifications
    /// rapprochées s'enchaînent ; si l'écriture échoue, l'état d'avant revient.
    private func update(_ change: (Program, Date) -> Program) async throws {
        guard let current = program else { throw ProgramEditorError.noProgram }
        let updated = change(current, environment.now())
        program = updated
        do {
            try await environment.programs.save(updated)
        } catch {
            if program == updated { program = current }
            throw error
        }
    }
}
