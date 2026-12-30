import Foundation
import Observation
import PulseContent
import PulseDomain
import PulseServices

/// What prevents a program change.
public enum ProgramEditorError: Error, Equatable, Sendable {
    /// No active program to modify.
    case noProgram
    /// No profile: the active program is recorded in it.
    case noProfile
    case unknownTemplate
    case unknownProgram
}

/// The program editor (spec M4 §11.1): the active program, its routines, its typical week, the other programs and the
/// templates. Each change is saved right away; those that fail throw an error and leave the previous state.
@MainActor
@Observable
public final class ProgramEditorModel {
    static let defaultProgramName = String(localized: "Mon programme", bundle: .module)

    /// The active program, `nil` without an active program.
    public private(set) var program: Program?
    /// The other programs that are not archived, which can be made active.
    public private(set) var otherPrograms: [Program] = []
    public let templates: [ProgramTemplate]
    public private(set) var errorMessage: String?
    /// True after the first read, successful or not: before it, the screen does not say « Aucun programme actif ».
    public private(set) var hasLoaded = false
    /// The anti-interference rules that the profile has turned off (spec M6 §9).
    public private(set) var disabledRules: [AntiInterferenceRule] = []
    /// The link that shares the active program, or why it cannot be shared (design of 2026-12-26, §6); `nil` without an
    /// active program. It follows the program: it is made again after each read and each change.
    public private(set) var shareLink: Result<URL, ProgramShareIssue>?

    @ObservationIgnored private let environment: TrainEnvironment
    /// The user's exercises at the last read, archived ones included: the link describes those the program uses.
    @ObservationIgnored private var userExercises: [UserExercise] = []

    public init(environment: TrainEnvironment) {
        self.environment = environment
        templates = environment.library.programTemplates
    }

    /// Reloads the profile and the programs. If a read fails, the editor keeps its last state and shows an error.
    public func load() async {
        do {
            try await reload()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes programmes.", bundle: .module)
        }
        hasLoaded = true
    }

    // MARK: - Active program

    public func rename(_ name: String) async throws {
        try await update { ProgramEditor.rename($0, to: name, now: $1) }
    }

    /// Puts the routine or run `dayID` (or a rest day, if `nil`) on `weekday`.
    public func assign(_ dayID: UUID?, to weekday: Weekday) async throws {
        try await update { ProgramEditor.assign(dayID, to: weekday, in: $0, now: $1) }
    }

    /// Adds an empty routine at the end of the program and returns its identifier.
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

    /// Adds a run at the end of the program, ready to run (an easy outing of 30 min), and returns its identifier.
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

    /// Copies the routine or run at the end of the program, named « … (copie) ».
    public func duplicate(_ dayID: UUID) async throws {
        try await update { ProgramEditor.duplicateDay(id: dayID, in: $0, now: $1) }
    }

    /// Removes the routine or run from the program and from the typical week.
    public func remove(_ dayID: UUID) async throws {
        try await update { ProgramEditor.removeDay(id: dayID, from: $0, now: $1) }
    }

    // MARK: - Block

    /// The length offered for a new block.
    public static let defaultBlockWeeks = 6

    /// The Mondays where a block can start: the one of the current week, then the next eight.
    public var blockStartChoices: [Date] {
        let calendar = environment.calendar
        let monday = TrainingBlock.monday(of: environment.now(), calendar: calendar)
        return (0...8).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: monday) }
    }

    /// The Monday offered for a new block: next Monday.
    public var defaultBlockStart: Date {
        TrainingBlock.nextMonday(after: environment.now(), calendar: environment.calendar)
    }

    /// The first Monday of the block of the active program, as a date; `nil` without a block.
    public var blockStart: Date? {
        program?.block?.start(calendar: environment.calendar)
    }

    /// The week of the block in progress today; `nil` without a block, before its start or after its end.
    public var currentBlockWeek: BlockWeek? {
        guard case .running(let week)? = program?.block?.position(on: environment.now(), calendar: environment.calendar) else {
            return nil
        }
        return week
    }

    /// Organizes the active program into a block of `weeks` weeks (4 to 8) starting the week of `start` (its Monday).
    public func setBlock(weeks: Int, start: Date) async throws {
        let block = TrainingBlock(weeks: weeks, startingWeekOf: start, calendar: environment.calendar)
        try await update { ProgramEditor.setBlock(block, in: $0, now: $1) }
    }

    /// « lundi 14 décembre ».
    public func mondayText(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.wide).day().month(.wide) }
    }

    /// « 6 semaines, dès le lundi 14 décembre »; nil without a block.
    public var blockSummary: String? {
        guard let block = program?.block, let start = blockStart else { return nil }
        let day = mondayText(start)
        return String(localized: "\(BlockText.duration(weeks: block.weeks)), dès le \(day)", bundle: .module)
    }

    /// Where the block stands: « Semaine 3 / 6 · Accumulation », « Pas encore commencé », « Terminé ».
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

    /// Removes the block: progression moves forward session by session again.
    public func removeBlock() async throws {
        try await update { ProgramEditor.setBlock(nil, in: $0, now: $1) }
    }

    // MARK: - Anti-interference rules

    /// Turns an anti-interference rule on or off. It applies, or its upcoming moves disappear, at the next
    /// run of the day.
    public func setRule(_ rule: AntiInterferenceRule, enabled: Bool) async throws {
        let now = environment.now()
        let result = try await environment.profiles.update { profile in
            profile.setRule(rule, enabled: enabled)
            profile.updatedAt = now
        }
        guard let result else { throw ProgramEditorError.noProfile }
        disabledRules = result.after.antiInterferenceRulesDisabled
    }

    // MARK: - Programs

    /// Makes `programID` active. An unknown or archived program is refused.
    public func activate(_ programID: UUID) async throws {
        _ = try await requireProfile()
        guard let target = try await environment.programs.program(id: programID), !target.isArchived else {
            throw ProgramEditorError.unknownProgram
        }
        try await makeActive(target.id)
        try await reload()
    }

    /// Copies the template `templateID`, adapted to the equipment, the sore areas and the rest days of the profile, then makes it active.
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

    /// Creates an empty program, named « Mon programme » if `name` is empty, then makes it active.
    public func createEmpty(named name: String) async throws {
        _ = try await requireProfile()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = ProgramEditor.emptyProgram(name: trimmed.isEmpty ? Self.defaultProgramName : trimmed, now: environment.now())
        try await environment.programs.save(created)
        try await makeActive(created.id)
        try await reload()
    }

    /// Archives the program. If it was active, no program is active anymore: another one is chosen afterward.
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

    // MARK: - Internal

    private func requireProfile() async throws -> UserProfile {
        guard let profile = try await environment.profiles.load() else { throw ProgramEditorError.noProfile }
        return profile
    }

    /// Only touches the active program of the profile: another write to the profile during the adoption is kept.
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
        userExercises = try await environment.userExercises.all(includeArchived: true)
        if let activeID {
            program = try await environment.programs.program(id: activeID)
        } else {
            program = nil
        }
        otherPrograms = all.filter { $0.id != activeID }
        refreshShareLink()
    }

    /// Applies `change` to the active program and saves it. The state changes before the write, so that two close
    /// changes chain; if the write fails, the previous state comes back.
    private func update(_ change: (Program, Date) -> Program) async throws {
        guard let current = program else { throw ProgramEditorError.noProgram }
        let updated = change(current, environment.now())
        program = updated
        refreshShareLink()
        do {
            try await environment.programs.save(updated)
        } catch {
            if program == updated {
                program = current
                refreshShareLink()
            }
            throw error
        }
    }
}

// The link of the active program.
extension ProgramEditorModel {
    /// « Partager le programme » was tapped: counted, with nothing of the program.
    public func shareTapped() {
        environment.analytics.track(.programShared)
    }

    /// The page of the site in the language of the app, with the program after `#`.
    private func refreshShareLink() {
        shareLink = program.map { program in
            ProgramLinkWriter.address(of: program, userExercises: userExercises, french: PulseLocale.isFrench()).flatMap { address in
                // An address is base64url text after a fixed start: it always makes a URL.
                URL(string: address).map(Result.success) ?? .failure(.tooLarge)
            }
        }
    }
}
