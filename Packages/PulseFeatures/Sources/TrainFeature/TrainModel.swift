import Foundation
import Observation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Une routine du programme actif, telle que la liste « Mes routines » la résume.
public struct RoutineSummary: Sendable, Equatable, Identifiable {
    public var day: RoutineDay
    public var exerciseCount: Int
    /// La durée estimée d'une séance de musculation ; l'objectif de durée d'une course (0 sans objectif de durée).
    public var estimatedMinutes: Int
    /// Les jours de la semaine type où la routine tombe, de lundi à dimanche.
    public var weekdays: [Weekday]

    public init(day: RoutineDay, exerciseCount: Int, estimatedMinutes: Int, weekdays: [Weekday]) {
        self.day = day
        self.exerciseCount = exerciseCount
        self.estimatedMinutes = estimatedMinutes
        self.weekdays = weekdays
    }

    public var id: UUID { day.id }
}

/// L'état de l'onglet « Séance » : la séance du jour, la prochaine course et les routines du programme actif.
/// Le score du jour est relu tel qu'enregistré, sans relire Apple Santé : l'accueil s'en charge.
@MainActor
@Observable
public final class TrainModel {
    public private(set) var today: TodaySession?
    public private(set) var program: Program?
    public private(set) var routines: [RoutineSummary] = []
    /// La course du jour, ou la prochaine, d'après la semaine datée : les déplacements du Planning comptent.
    public private(set) var nextRun: NextSession?
    /// Les jours d'ici `nextRun`, de 0 (aujourd'hui) à 7 (même jour la semaine prochaine).
    private(set) var nextRunDaysAhead: Int?
    public private(set) var directory: ExerciseDirectory
    public private(set) var errorMessage: String?
    /// Le titre de la séance en cours, relu à chaque `refresh()` ; `nil` sans séance en cours.
    public private(set) var activeSessionTitle: String?
    /// Le jour de la semaine de la dernière lecture, pour dire « aujourd'hui » ou « demain » de la prochaine course.
    private(set) var weekday: Weekday?
    /// Vrai une fois le programme lu : avant, l'onglet ne dit ni « Aucun programme actif » ni « Aucune course au programme ».
    public private(set) var hasLoaded = false
    /// Faux tant qu'aucune séance n'est enregistrée (hors Apple Santé) : l'onglet offre l'import Hevy en haut. Vrai par défaut,
    /// pour ne pas l'afficher le temps de la première lecture ; une lecture qui échoue garde la valeur d'avant.
    public private(set) var hasHistory = true

    @ObservationIgnored let environment: TrainEnvironment
    /// Le profil et le score du jour de la dernière lecture : ils règlent ce qu'une séance lancée applique.
    @ObservationIgnored private var profile: UserProfile?
    @ObservationIgnored private var scoredToday: DailyRecovery?
    /// Le check-in du jour : sa réponse sur la douleur règle la hausse, score mesuré ou estimé (#273).
    @ObservationIgnored private var checkInToday: CheckIn?
    /// Les épisodes de douleur de la dernière lecture : toute routine lancée d'ici écarte ce qu'ils écartent (#245, #272).
    @ObservationIgnored private var painEpisodes: [PainEpisode] = []
    /// Le meilleur effort récent, d'où vient l'allure cible des courses lancées ; relu quand le programme a une course.
    @ObservationIgnored private var paceSource: RunPaceEffort?
    /// Vrai pendant une lecture : le raccourci « Lancer une course » l'attend avant de choisir la course.
    @ObservationIgnored public private(set) var isRefreshing = false
    /// Une demande arrivée pendant une lecture : la lecture en cours en refait une à la fin.
    @ObservationIgnored private var needsRefresh = false

    public init(environment: TrainEnvironment) {
        self.environment = environment
        directory = ExerciseDirectory(library: environment.library, userExercises: [])
    }

    /// Relit le profil, le programme actif, le score du jour et les exercices de l'utilisateur. Un appel pendant une lecture
    /// rend la main tout de suite, et la lecture en cours en refait une à la fin (un check-in, une séance supprimée ou importée
    /// entre-temps est vu) ; si une lecture échoue, l'écran garde son dernier état et affiche une erreur.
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
            // L'offre d'import garde son dernier état.
        }
        do {
            let profile = try await environment.profiles.load()
            let program = try await activeProgram(of: profile)
            let (recovery, checkIn) = try await todaysRecovery(now: now)
            let overrides = try await overrides(now: now)
            var planned = TodayPlanner.plan(program: program, on: now, calendar: environment.calendar, overrides: overrides)
            var painChanges: [PainChange] = []
            let episodes = await environment.pains?.episodesOrNone() ?? []
            // Une douleur en cours écarte de la séance du jour ce qui sollicite sa zone, comme sur l'accueil (#245).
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

    /// Le modèle de la bibliothèque d'exercices, sur le même environnement que l'onglet.
    public func libraryModel(mode: LibraryMode) -> LibraryModel {
        LibraryModel(environment: environment, mode: mode)
    }

    /// Le modèle de l'éditeur de programme, sur le même environnement que l'onglet.
    public func programEditorModel() -> ProgramEditorModel {
        ProgramEditorModel(environment: environment)
    }

    /// Le modèle de l'éditeur de la routine `dayID` du programme `programID`.
    public func routineEditorModel(programID: UUID, dayID: UUID) -> RoutineEditorModel {
        RoutineEditorModel(environment: environment, programID: programID, dayID: dayID)
    }

    /// Le modèle de l'éditeur de la course `dayID` du programme `programID`.
    public func runDayEditorModel(programID: UUID, dayID: UUID) -> RunDayEditorModel {
        RunDayEditorModel(environment: environment, programID: programID, dayID: dayID)
    }

    /// Le modèle de l'historique des séances, sur le même environnement que l'onglet.
    public func historyModel() -> HistoryModel {
        HistoryModel(environment: environment)
    }

    /// Le modèle du parcours d'import de l'historique Hevy.
    public func hevyImportModel() -> HevyImportModel {
        HevyImportModel(environment: environment)
    }

    /// Le modèle du détail de la séance `sessionID`.
    public func sessionDetailModel(sessionID: UUID) -> SessionDetailModel {
        SessionDetailModel(environment: environment, sessionID: sessionID)
    }

    /// Ajoute une routine vide au programme actif, relit l'onglet et rend l'identifiant de la routine.
    public func addRoutine(named name: String) async throws -> UUID {
        let editor = programEditorModel()
        await editor.load()
        let id = try await editor.addRoutine(named: name)
        await refresh()
        return id
    }

    /// La routine `dayID` du programme actif avec les ajustements du jour (le score du jour et « Séance d'origine » s'il a été
    /// choisie), sans les exercices qu'une douleur en cours écarte, comme la séance du jour (#272). `nil` pour un jour inconnu
    /// ou une course, qui se lance par `runLaunch(routine:)`.
    public func launch(routine dayID: UUID) -> SessionLaunch? {
        guard let day = program?.days.first(where: { $0.id == dayID }), day.kind == .strength else { return nil }
        let spared = environment.pains?.adjust(day, profile: profile, episodes: painEpisodes).day ?? day
        return launch(spared)
    }

    /// `day` avec les ajustements du jour, la décharge (anticipée ou prévue) et la semaine du bloc comprises (#247).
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

    /// La séance de musculation du jour, ajustée ou d'origine, sans les exercices qu'une douleur en cours écarte ; `nil` un jour
    /// de repos, de course ou sans programme.
    public func launchToday() -> SessionLaunch? {
        guard case .strength(let day) = today?.plannedDay else { return nil }
        return launch(day)
    }

    /// Une séance sans routine, sous la règle de hausse du jour.
    public func freeLaunch() -> SessionLaunch {
        let policy = ProgressionPolicy.make(recovery: scoredToday, adaptationEnabled: profile?.adaptationEnabled ?? true,
                                            startsOriginalAfterOverreach: scoredToday?.category == .overreached,
                                            checkInPain: checkInToday?.answers.pain)
        return SessionLaunch.free(policy: policy)
    }

    /// La course que « Courir » lance : celle du jour, ajustée comme sur l'accueil, quand le programme en place une aujourd'hui ;
    /// sinon une course libre. La prochaine course d'un autre jour ne se lance pas : « Courir » ne la devance pas.
    public func runLaunch() -> RunLaunch {
        guard let day = todaysRun else { return .free() }
        return .planned(day, programID: program?.id, adjusted: today?.status == .adjusted ? today?.adjusted : nil,
                        paceSource: paceSource, easesPace: today?.easesRunPace == true)
    }

    /// La course `dayID` de « Mes routines », titrée comme sur l'accueil, et ajustée comme lui quand c'est la course du jour ;
    /// `nil` pour un jour inconnu ou une routine de musculation.
    public func runLaunch(routine dayID: UUID) -> RunLaunch? {
        guard let day = program?.days.first(where: { $0.id == dayID }), day.kind == .run else { return nil }
        let isToday = todaysRun?.id == dayID
        let adjusted = isToday && today?.status == .adjusted ? today?.adjusted : nil
        return .planned(day, programID: program?.id, adjusted: adjusted, paceSource: paceSource,
                        easesPace: isToday && today?.easesRunPace == true)
    }

    /// Vrai quand `runLaunch()` rend la course du jour plutôt qu'une course libre ; le libellé du bouton en dépend, pour dire ce
    /// que le bouton lance même quand la semaine datée a déplacé la course.
    var runLaunchIsPlanned: Bool {
        todaysRun != nil
    }

    /// La course de la semaine datée d'aujourd'hui, déplacements compris ; `nil` sans course aujourd'hui.
    private var todaysRun: RoutineDay? {
        guard case .run(let day)? = today?.plannedDay else { return nil }
        return day
    }

    // MARK: - Interne

    /// Les exercices de l'utilisateur, archivés compris : une routine peut encore les nommer. Si la lecture échoue,
    /// l'annuaire précédent est gardé.
    private func refreshDirectory() async {
        guard let userExercises = try? await environment.userExercises.all(includeArchived: true) else { return }
        directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
    }

    private func activeProgram(of profile: UserProfile?) async throws -> Program? {
        guard let id = profile?.activeProgramID else { return nil }
        return try await environment.programs.program(id: id)
    }

    /// Les lignes de la semaine datée d'aujourd'hui et des 7 jours suivants.
    private func overrides(now: Date) async throws -> [ScheduledDay] {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: now)
        guard let scheduledDays = environment.scheduledDays,
              let end = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }
        return try await scheduledDays.days(from: today, to: end)
    }

    /// Le score enregistré pour le jour de `now`, et le check-in du jour dès qu'il y a un score : il fait le score estimé, ou le
    /// ressenti ajouté au score mesuré, et sa réponse sur la douleur bloque la hausse dans les deux cas (#273). Aucun avant 4 h,
    /// l'accueil ne l'ayant pas encore calculé.
    private func todaysRecovery(now: Date) async throws -> (DailyRecovery?, CheckIn?) {
        let calendar = environment.calendar
        let day = calendar.startOfDay(for: now)
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return (nil, nil) }
        let recovery = try await environment.recovery.dailyRecoveries(from: day, to: next).first
        guard recovery != nil else { return (nil, nil) }
        return (recovery, try await environment.recovery.checkIns(from: day, to: next).first)
    }

    /// Les jours du programme dans leur ordre, avec les jours de la semaine type où ils tombent.
    private func summaries(of program: Program) -> [RoutineSummary] {
        program.days.sorted { $0.order < $1.order }.map { day in
            let minutes = day.kind == .run
                ? day.runTargetMinutes ?? 0
                : SessionSummary.make(day: day, directory: directory).estimatedMinutes
            return RoutineSummary(day: day, exerciseCount: day.exercises.count, estimatedMinutes: minutes,
                                  weekdays: weekdays(of: day, in: program))
        }
    }

    private func weekdays(of day: RoutineDay, in program: Program) -> [Weekday] {
        Weekday.allCases.filter { weekday in
            program.weekLayout.indices.contains(weekday.index) && program.weekLayout[weekday.index] == day.id
        }
    }

    /// La course du jour, sinon la première des 7 jours suivants, comme la carte du jour : la ligne de la semaine datée d'un jour
    /// (course déplacée, ajoutée, retirée ou rendue facile) l'emporte, et un jour sans ligne suit la semaine type.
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
