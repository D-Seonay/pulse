import Foundation
import Observation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// A routine of the active program, as the « Mes routines » list summarizes it.
public struct RoutineSummary: Sendable, Equatable, Identifiable {
    public var day: RoutineDay
    public var exerciseCount: Int
    /// The estimated duration of a strength session; the duration target of a run (0 without a duration target).
    public var estimatedMinutes: Int
    /// The days of the template week the routine falls on, from Monday to Sunday.
    public var weekdays: [Weekday]

    public init(day: RoutineDay, exerciseCount: Int, estimatedMinutes: Int, weekdays: [Weekday]) {
        self.day = day
        self.exerciseCount = exerciseCount
        self.estimatedMinutes = estimatedMinutes
        self.weekdays = weekdays
    }

    public var id: UUID { day.id }
}

/// The state of the « Séance » tab: the day's session, the next run and the active program's routines.
/// The day's score is reread as saved, without rereading Apple Health: Today takes care of that.
@MainActor
@Observable
public final class TrainModel {
    public private(set) var today: TodaySession?
    public private(set) var program: Program?
    public private(set) var routines: [RoutineSummary] = []
    /// The day's run, or the next one, from the dated week: Planning moves count.
    public private(set) var nextRun: NextSession?
    /// The days from now to `nextRun`, from 0 (today) to 7 (same day next week).
    private(set) var nextRunDaysAhead: Int?
    public private(set) var directory: ExerciseDirectory
    public private(set) var errorMessage: String?
    /// The title of the session in progress, reread on each `refresh()`; `nil` without a session in progress.
    public private(set) var activeSessionTitle: String?
    /// The weekday of the last read, to say « aujourd'hui » or « demain » for the next run.
    private(set) var weekday: Weekday?
    /// True once the program is read: before that, the tab says neither « Aucun programme actif » nor « Aucune course au programme ».
    public private(set) var hasLoaded = false
    /// False as long as no session is saved (outside Apple Health): the tab offers the Hevy import at the top. True by default,
    /// so it is not shown during the first read; a read that fails keeps the previous value.
    public private(set) var hasHistory = true
    /// Raised each time a program received by link is saved: the program editor, when it is on screen, reads the programs
    /// again instead of showing those from before.
    public private(set) var programsVersion = 0

    @ObservationIgnored let environment: TrainEnvironment
    /// The sheet model of the last link received, kept for its request: the sheet can be built again without the link being
    /// read, or counted, twice.
    @ObservationIgnored private var receivedProgram: (request: UUID, model: ReceivedProgramModel)?
    /// The profile and the day's score from the last read: they set what a started session applies.
    @ObservationIgnored private var profile: UserProfile?
    @ObservationIgnored private var scoredToday: DailyRecovery?
    /// The day's check-in: its answer about pain sets the increase, measured or estimated score (#273).
    @ObservationIgnored private var checkInToday: CheckIn?
    /// The pain episodes from the last read: any routine started from here drops what they drop (#245, #272).
    @ObservationIgnored private var painEpisodes: [PainEpisode] = []
    /// The best recent effort, where the target pace of started runs comes from; reread when the program has a run.
    @ObservationIgnored private var paceSource: RunPaceEffort?
    /// True during a read: the « Lancer une course » shortcut waits for it before choosing the run.
    @ObservationIgnored public private(set) var isRefreshing = false
    /// A request that arrived during a read: the read in progress does another one at the end.
    @ObservationIgnored private var needsRefresh = false

    public init(environment: TrainEnvironment) {
        self.environment = environment
        directory = ExerciseDirectory(library: environment.library, userExercises: [])
    }

    /// Rereads the profile, the active program, the day's score and the user's exercises. A call during a read returns
    /// immediately, and the read in progress does another one at the end (a check-in, a deleted or imported session in the
    /// meantime is seen); if a read fails, the screen keeps its last state and shows an error.
    public func refresh() async {
        guard !isRefreshing else {
            needsRefresh = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            needsRefresh = false
            await read()
        } while needsRefresh
    }

    private func read() async {
        let now = environment.now()
        await refreshDirectory()
        let active = await environment.activeSession.current()
        activeSessionTitle = active?.title
        do {
            hasHistory = try await environment.workouts.oldestRecordedStart() != nil
        } catch {
            // The import offer keeps its last state.
        }
        do {
            let profile = try await environment.profiles.load()
            let program = try await activeProgram(of: profile)
            let (recovery, checkIn) = try await todaysRecovery(now: now)
            let overrides = try await overrides(now: now)
            var planned = TodayPlanner.plan(program: program, on: now, calendar: environment.calendar, overrides: overrides)
            var painChanges: [PainChange] = []
            let episodes = await environment.pains?.episodesOrNone() ?? []
            // A pain in progress drops from the day's session what works its area, as on Today (#245).
            if let pains = environment.pains, case .strength(let day) = planned {
                let adjusted = pains.adjust(day, profile: profile, episodes: episodes)
                planned = .strength(adjusted.day)
                painChanges = adjusted.changes
            }
            painEpisodes = episodes
            self.profile = profile
            scoredToday = recovery
            checkInToday = checkIn
            self.program = program
            weekday = Weekday(date: now, calendar: environment.calendar)
            today = TodaySession(plannedDay: planned, recovery: recovery,
                                 deload: Deload.status(profile: profile, block: program?.block, now: now,
                                                       calendar: environment.calendar).isActive,
                                 painChanges: painChanges,
                                 block: BlockSchedule.today(block: program?.block, profile: profile, now: now,
                                                            calendar: environment.calendar))
            routines = program.map(summaries(of:)) ?? []
            paceSource = program?.days.contains(where: { $0.kind == .run }) == true
                ? await RunPaceReferences.best(workouts: environment.workouts, store: environment.runEfforts, now: now,
                                               calendar: environment.calendar)
                : nil
            let upcoming = program.flatMap { nextRun(in: $0, now: now, overrides: overrides) }
            nextRun = upcoming?.session
            nextRunDaysAhead = upcoming?.daysAhead
            hasLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire ton programme.", bundle: .module)
        }
    }

    /// The exercise library model, on the same environment as the tab.
    public func libraryModel(mode: LibraryMode) -> LibraryModel {
        LibraryModel(environment: environment, mode: mode)
    }

    /// The program editor model, on the same environment as the tab.
    public func programEditorModel() -> ProgramEditorModel {
        ProgramEditorModel(environment: environment)
    }

    /// The editor model of routine `dayID` of program `programID`.
    public func routineEditorModel(programID: UUID, dayID: UUID) -> RoutineEditorModel {
        RoutineEditorModel(environment: environment, programID: programID, dayID: dayID)
    }

    /// The editor model of run `dayID` of program `programID`.
    public func runDayEditorModel(programID: UUID, dayID: UUID) -> RunDayEditorModel {
        RunDayEditorModel(environment: environment, programID: programID, dayID: dayID)
    }

    /// The model of the sheet of a program received by link: `fragment` is what follows `#` in the link, `id` the request
    /// that opened it. The same request always gets the same model.
    public func receivedProgramModel(id: UUID, fragment: String) -> ReceivedProgramModel {
        if let receivedProgram, receivedProgram.request == id { return receivedProgram.model }
        let model = ReceivedProgramModel(environment: environment, fragment: fragment) { [weak self] in
            self?.programsVersion += 1
        }
        receivedProgram = (id, model)
        return model
    }

    /// The session history model, on the same environment as the tab.
    public func historyModel() -> HistoryModel {
        HistoryModel(environment: environment)
    }

    /// The model of the Hevy history import flow.
    public func hevyImportModel() -> HevyImportModel {
        HevyImportModel(environment: environment)
    }

    /// The model of the detail of session `sessionID`.
    public func sessionDetailModel(sessionID: UUID) -> SessionDetailModel {
        SessionDetailModel(environment: environment, sessionID: sessionID)
    }

    /// Adds an empty routine to the active program, rereads the tab and returns the routine's identifier.
    public func addRoutine(named name: String) async throws -> UUID {
        let editor = programEditorModel()
        await editor.load()
        let id = try await editor.addRoutine(named: name)
        await refresh()
        return id
    }

    /// Routine `dayID` of the active program with the day's adjustments (the day's score and « Séance d'origine » if it was
    /// chosen), without the exercises that a pain in progress drops, like the day's session (#272). `nil` for an unknown day
    /// or a run, which starts with `runLaunch(routine:)`.
    public func launch(routine dayID: UUID) -> SessionLaunch? {
        guard let day = program?.days.first(where: { $0.id == dayID }), day.kind == .strength else { return nil }
        let spared = environment.pains?.adjust(day, profile: profile, episodes: painEpisodes).day ?? day
        return launch(spared)
    }

    /// `day` with the day's adjustments, the deload (early or planned) and the block week included (#247).
    private func launch(_ day: RoutineDay) -> SessionLaunch {
        let now = environment.now()
        return SessionLaunch.routine(day, programID: program?.id, recovery: scoredToday,
                                     originalChosen: scoredToday?.originalSessionChosen == true, profile: profile,
                                     checkIn: checkInToday,
                                     deload: Deload.status(profile: profile, block: program?.block, now: now,
                                                           calendar: environment.calendar),
                                     block: BlockSchedule.today(block: program?.block, profile: profile, now: now,
                                                                calendar: environment.calendar))
    }

    /// The day's strength session, adjusted or original, without the exercises that a pain in progress drops; `nil` on a rest
    /// day, a run day or without a program.
    public func launchToday() -> SessionLaunch? {
        guard case .strength(let day) = today?.plannedDay else { return nil }
        return launch(day)
    }

    /// A session without a routine, under the day's increase rule.
    public func freeLaunch() -> SessionLaunch {
        let policy = ProgressionPolicy.make(recovery: scoredToday, adaptationEnabled: profile?.adaptationEnabled ?? true,
                                            startsOriginalAfterOverreach: scoredToday?.category == .overreached,
                                            checkInPain: checkInToday?.answers.pain)
        return SessionLaunch.free(policy: policy)
    }

    /// The run that « Courir » starts: the day's, adjusted as on Today, when the program places one today; otherwise a free
    /// run. The next run of another day is not started: « Courir » does not bring it forward.
    public func runLaunch() -> RunLaunch {
        guard let day = todaysRun else { return .free() }
        return .planned(day, programID: program?.id, adjusted: today?.status == .adjusted ? today?.adjusted : nil,
                        paceSource: paceSource, easesPace: today?.easesRunPace == true)
    }

    /// Run `dayID` of « Mes routines », titled as on Today, and adjusted like it when it is the day's run; `nil` for an
    /// unknown day or a strength routine.
    public func runLaunch(routine dayID: UUID) -> RunLaunch? {
        guard let day = program?.days.first(where: { $0.id == dayID }), day.kind == .run else { return nil }
        let isToday = todaysRun?.id == dayID
        let adjusted = isToday && today?.status == .adjusted ? today?.adjusted : nil
        return .planned(day, programID: program?.id, adjusted: adjusted, paceSource: paceSource,
                        easesPace: isToday && today?.easesRunPace == true)
    }

    /// True when `runLaunch()` returns the day's run rather than a free run; the button label depends on it, to say what the
    /// button starts even when the dated week moved the run.
    var runLaunchIsPlanned: Bool {
        todaysRun != nil
    }

    /// The run of today's dated week, moves included; `nil` without a run today.
    private var todaysRun: RoutineDay? {
        guard case .run(let day)? = today?.plannedDay else { return nil }
        return day
    }

    // MARK: - Internal

    /// The user's exercises, archived included: a routine can still name them. If the read fails,
    /// the previous directory is kept.
    private func refreshDirectory() async {
        guard let userExercises = try? await environment.userExercises.all(includeArchived: true) else { return }
        directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
    }

    private func activeProgram(of profile: UserProfile?) async throws -> Program? {
        guard let id = profile?.activeProgramID else { return nil }
        return try await environment.programs.program(id: id)
    }

    /// The rows of today's dated week and the next 7 days.
    private func overrides(now: Date) async throws -> [ScheduledDay] {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: now)
        guard let scheduledDays = environment.scheduledDays,
              let end = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }
        return try await scheduledDays.days(from: today, to: end)
    }

    /// The score saved for the day of `now`, and the day's check-in as soon as there is a score: it makes the estimated score,
    /// or the how-the-user-feels answer added to the measured score, and its answer about pain blocks the increase in both
    /// cases (#273). None before 4:00, since Today has not computed it yet.
    private func todaysRecovery(now: Date) async throws -> (DailyRecovery?, CheckIn?) {
        let calendar = environment.calendar
        let day = calendar.startOfDay(for: now)
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return (nil, nil) }
        let recovery = try await environment.recovery.dailyRecoveries(from: day, to: next).first
        guard recovery != nil else { return (nil, nil) }
        return (recovery, try await environment.recovery.checkIns(from: day, to: next).first)
    }

    /// The program's days in their order, with the days of the template week they fall on.
    private func summaries(of program: Program) -> [RoutineSummary] {
        program.days.sorted { $0.order < $1.order }.map { day in
            let minutes = day.kind == .run
                ? day.runTargetMinutes ?? 0
                : day.mixedCircuit?.estimatedMinutes ?? SessionSummary.make(day: day, directory: directory).estimatedMinutes
            // A mixed day counts the steps of all its rounds where a strength day counts its exercises.
            let count = day.mixedCircuit?.sequence.count ?? day.exercises.count
            return RoutineSummary(day: day, exerciseCount: count, estimatedMinutes: minutes,
                                  weekdays: weekdays(of: day, in: program))
        }
    }

    private func weekdays(of day: RoutineDay, in program: Program) -> [Weekday] {
        Weekday.allCases.filter { weekday in
            program.weekLayout.indices.contains(weekday.index) && program.weekLayout[weekday.index] == day.id
        }
    }

    /// The day's run, otherwise the first one in the next 7 days, like the day card: a dated week row for a day (run moved,
    /// added, removed or made easy) wins, and a day without a row follows the template week.
    private func nextRun(in program: Program, now: Date, overrides: [ScheduledDay]) -> (session: NextSession, daysAhead: Int)? {
        let calendar = environment.calendar
        for offset in 0...Weekday.allCases.count {
            guard let date = calendar.date(byAdding: .day, value: offset, to: now),
                  let day = TodayPlanner.routineDay(of: program, on: date, calendar: calendar, overrides: overrides),
                  day.kind == .run else { continue }
            return (NextSession(day: day, weekday: Weekday(date: date, calendar: calendar)), offset)
        }
        return nil
    }
}
