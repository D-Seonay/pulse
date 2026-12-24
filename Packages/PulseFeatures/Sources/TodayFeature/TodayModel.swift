import CheckInFeature
import Foundation
import Observation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The state of the « Aujourd'hui » tab: greeting, today's score and its factors, today's session card,
/// check-in if data is missing. All reads and writes go through the daily refresher.
@MainActor
@Observable
public final class TodayModel {
    public private(set) var greeting: String
    public private(set) var dateText: String
    public private(set) var lastSync: Date?
    public private(set) var score: TodayScore?
    public private(set) var factors: [FactorDisplay] = []
    public private(set) var marker: String?
    public private(set) var session: TodaySession?
    /// Today's day of the week, to say « demain » for the next session on a rest day.
    var weekday: Weekday { Weekday(date: environment.now(), calendar: environment.calendar) }
    /// The card of today's session; loading until the first refresh has read the program.
    private(set) var card: SessionCardState = .loading
    /// Yesterday's session to catch up, reloaded at each refresh; `nil` without an offer or once dismissed.
    var catchUpOffer: CatchUpOffer?
    /// The failure of the catch-up, shown under the question.
    var catchUpError: String?
    /// True during the catch-up: both buttons of the question stay disabled.
    var isCatchingUp = false
    /// The training break covering today, its error and whether it is being ended (`TodayModel+Pause`).
    var pauseCard = PauseCardState()
    /// The training load card: hidden until the history covers 28 days.
    private(set) var load: LoadCardContent = .hidden
    /// The deload week to propose: the ACWR stayed ≥ 1.5 two days in a row (spec M6 §10).
    private(set) var deloadOffer: DeloadOffer?
    /// The trend tiles over 14 days: variability, resting heart rate, sleep. Empty before the first read.
    private(set) var trends: [TrendTile] = []
    /// The sheet opened from the session card: the 20 min of mobility.
    public var sheet: TodaySheet?
    /// The « Pourquoi » screen of today's score; nil while there is no score for the day.
    private(set) var why: WhyContent?
    /// True when the « Pourquoi » screen is pushed onto the Today stack.
    var isShowingWhy = false
    /// True when the Night screen is pushed from the Sleep tile.
    var isShowingNight = false
    /// Changes at each request for the Night screen (a bedtime reminder tapped): the view opens it if it has a night to show.
    private(set) var nightRequests = 0

    /// True when a night of the cache (60 days, `NightHistory.historyDays`) has sleep: the Night screen has something to open.
    private(set) var hasNightInCache = false

    /// The Sleep tile opens the Night screen as soon as a night of the cache has sleep, like the Night screen that goes through the whole
    /// cache, even if none falls in the 14 days of the tile; without a night, it stays not tappable (sleep spec §6.4).
    var canOpenNight: Bool { hasNightInCache }
    public private(set) var isLoading = false
    /// True when the last read could not compute the score: without a displayed score, the card says so and offers to retry.
    public private(set) var scoreFailed = false
    public internal(set) var errorMessage: String?
    /// The failure to save the deload choice, shown on the proposal card.
    public internal(set) var deloadErrorMessage: String?
    /// False while access to Apple Health has never been requested on this device: the check-in banner then offers
    /// « Connecter Apple Santé » instead of talking about a watch. True without an access service.
    var healthAccessRequested = true
    /// True during the access request: the banner button stays disabled.
    var isConnectingHealth = false
    /// The failure of the access request, shown on the banner.
    var healthAccessError: String?
    public let checkIn = CheckInForm()
    /// True while the check-in is being saved: its button stays disabled.
    public private(set) var isSubmittingCheckIn = false
    /// The morning feeling, given from the « Pourquoi » screen when the score is measured.
    let feeling = CheckInForm()
    /// The tags and note of last evening, on the « Hier soir » card; `nil` without a journal.
    let journal: JournalEditorModel?
    /// True when the log is pushed from the « Hier soir » card.
    var isShowingCarnet = false
    /// What marked yesterday evening and whose gap the next day is clear: the « Hier soir » section of « Pourquoi ».
    var lastEveningImpacts: [TagImpact] = []
    var isSubmittingFeeling = false
    var feelingError: String?
    /// The pains in progress during the year, the « J'ai une douleur » sheet and the follow-up question (#245).
    var pain = TodayPainState()
    /// The recap of the finished block of the active program, with « Relancer un bloc » and « Plus tard » (#247).
    var blockEnd = TodayBlockEndState()

    @ObservationIgnored let environment: TodayEnvironment
    /// The content and the user's exercises, reloaded at each refresh to name and count the muscles of the sessions.
    @ObservationIgnored private var directory: ExerciseDirectory
    /// Changes at each score write (check-in, session choice). Since the refresher serializes its operations, the guard
    /// can no longer discard a stale read: it only serves as a defense, and at worst may discard without harm a result
    /// newer than the score written.
    @ObservationIgnored private var scoreEpoch = 0
    /// Today's check-in, which makes the estimated score or the feeling added to the measured score: reloaded with the day, or the answers
    /// Today has just saved.
    @ObservationIgnored var todayCheckIn: CheckIn?
    /// What the « Pourquoi » screen says about the calculation, reloaded from the nights at each refresh.
    @ObservationIgnored private var insight: RecoveryInsight?
    /// The day of the last refresh: one more day and the check-in form starts from zero again.
    @ObservationIgnored private var lastRefreshDay: Date?
    /// A request that arrived during a read: the read in progress does another one at the end.
    @ObservationIgnored private var needsRefresh = false
    /// The profile of the last refresh: it sets the load increase and the session launch.
    @ObservationIgnored private(set) var profile: UserProfile?
    /// The active program of the last refresh: its block sets the planned deload and the end-of-block card (#247).
    @ObservationIgnored private(set) var program: Program?
    /// The session in progress, today's recap and the exercise history, reloaded at each refresh.
    @ObservationIgnored private var live = LiveReading()
    /// The day whose score was last reported as viewed: once a day per launch (docs/analytics.md).
    @ObservationIgnored var scoreViewReportedDay: Date?

    public init(environment: TodayEnvironment) {
        self.environment = environment
        directory = ExerciseDirectory(library: environment.library, userExercises: [])
        journal = environment.journal.map { JournalEditorModel(service: $0, day: $0.lastEvening()) }
        greeting = Self.greeting(firstName: nil)
        dateText = Self.dateText(environment.now(), calendar: environment.calendar)
        // The « Hier soir » card changed: the section of « Pourquoi » follows.
        journal?.onSaved = { [weak self] in
            Task { await self?.refreshLastEveningImpacts() }
        }
    }

    /// Requests the Night screen: a bedtime reminder tapped. The view pushes it only when a night of the cache has something to
    /// open; otherwise Today stays displayed.
    public func requestNight() {
        nightRequests += 1
    }

    /// The time of the last successful Apple Health read, « 08:00 »; preceded by the day when it is not today,
    /// « hier 08:00 », « 30 oct. 08:00 »: an old sync does not pass for this morning's.
    public var lastSyncText: String? {
        lastSync.map { date -> String in
            let time = Self.timeText(date, calendar: environment.calendar)
            guard let day = Self.syncDay(date, now: environment.now(), calendar: environment.calendar, spoken: false) else {
                return time
            }
            return "\(day) \(time)"
        }
    }

    /// Reloads the profile, the active program and Apple Health, recomputes the score and the session. A call during a read returns
    /// right away: the scene activation cannot race a manual refresh. The read in progress
    /// does one more at the end, only one: a deleted session or an import that arrived in the meantime is seen (#207).
    public func refresh() async {
        guard !isLoading else {
            needsRefresh = true
            return
        }
        isLoading = true
        defer { isLoading = false }
        repeat {
            needsRefresh = false
            await read()
        } while needsRefresh
    }

    private func read() async {
        let now = environment.now()
        let epoch = scoreEpoch
        dateText = Self.dateText(now, calendar: environment.calendar)
        resetCheckInOnNewDay(now)

        let day = await environment.refresher.refresh(origin: .foreground)
        healthAccessRequested = await environment.healthAccess?.wasRequested() ?? true
        await refreshDirectory()
        await refreshJournal()
        await refreshPains()
        profile = day.profile
        pauseCard.pause = day.profile?.trainingBreaks.covering(now, calendar: environment.calendar)
        program = day.program
        live = await environment.readLive(plannedDay: day.plannedDay, previous: live, directory: directory)
        greeting = Self.greeting(firstName: day.profile?.firstName)
        if let readAt = day.readAt {
            lastSync = readAt
        }
        if epoch == scoreEpoch {
            showScoreAndSession(of: day)
        }
        await refreshCatchUpOffer()
        await refreshBlockReview(now: now)
        await updateLoadAndTrends(day: day, now: now)
    }

    /// Saves the check-in answers. No effect outside the « check-in à faire » case, with incomplete answers
    /// or during a save already in progress.
    public func submitCheckIn() async {
        guard !isSubmittingCheckIn, case .needsCheckIn = score, let answers = checkIn.answers else { return }
        isSubmittingCheckIn = true
        defer { isSubmittingCheckIn = false }
        // A second failure repeats the same message: clearing it first makes VoiceOver announce it again.
        errorMessage = nil
        do {
            let estimated = try await environment.refresher.saveCheckIn(answers)
            errorMessage = nil
            checkIn.selection = [:]
            // A measured score that arrived in the meantime keeps the measurement: the check-in only adds the feeling.
            todayCheckIn = CheckIn(day: estimated.day, answers: answers, score: CheckInScorer.score(answers),
                                   createdAt: estimated.createdAt, updatedAt: estimated.updatedAt)
            applyWritten(estimated)
            environment.analytics.track(.checkInCompleted)
            await environment.checkInReminders?.reschedule()
            environment.onDataChanged()
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer ton check-in.", bundle: .module)
        }
    }

    /// Keeps the original session (`true`) or goes back to the adjusted session (`false`). If the choice is refused
    /// (no score today, write impossible), Today reloads to show the session actually saved.
    public func chooseOriginalSession(_ chosen: Bool) async {
        do {
            applyWritten(try await environment.refresher.chooseOriginalSession(chosen))
        } catch {
            await refresh()
        }
    }

    // MARK: - Internal

    /// Reloads the user's exercises, archived ones included: a planned session can still name them. If the read fails,
    /// the previous directory is kept.
    /// The content and the user's exercises of the last refresh: the log names notes by exercise.
    var currentDirectory: ExerciseDirectory { directory }

    private func refreshDirectory() async {
        guard let userExercises = try? await environment.userExercises.all(includeArchived: true) else { return }
        directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
    }

    /// Shows the score read by the refresh and the session it adjusts.
    private func showScoreAndSession(of day: DayRefresh) {
        scoreFailed = day.score == nil
        if let updated = day.score {
            apply(updated)
            todayCheckIn = day.checkIn
            insight = TodayInsight.make(nights: day.allNights, now: environment.now(), sleepGoalMinutes: SleepGoal.minutes(of: day.profile),
                                        cycle: day.cycle, calendar: environment.calendar)
            show(day.session)
        } else {
            // The calculation failed: the displayed score stays if it is today's, the session follows the reloaded program.
            dropScoreOfAnotherDay()
            show(day.session.rescored(scoredToday, deload: session?.isDeload == true))
        }
    }

    /// The nights read make the trends; the sessions of the last 28 days (and the other Apple Health workouts) make the load ratio,
    /// and yesterday's make the deload offer. The history starts where the one in Stats does, so both screens show the same
    /// ratio: it comes from the oldest recorded session, read without loading the history.
    /// If the sessions cannot be read, the card keeps its last content.
    private func updateLoadAndTrends(day: DayRefresh, now: Date) async {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: now)
        trends = TrendTile.make(nights: day.nights, day: today, calendar: calendar)
        hasNightInCache = day.nights.contains { $0.sleep != nil }
        guard let start = calendar.date(byAdding: .day, value: -LoadCalculator.requiredHistoryDays, to: today),
              let loadStart = calendar.date(byAdding: .day, value: 1, to: start),
              let end = calendar.date(byAdding: .day, value: 1, to: today),
              let sessions = try? await environment.workouts.sessions(from: start, to: end) else { return }
        // No recorded session gives `nil`, which is not a read failure.
        let oldest: Date?
        do {
            oldest = try await environment.workouts.oldestRecordedStart()
        } catch {
            return
        }
        let historyStart = TrainingLoad.historyStart(oldestRecorded: oldest, onboardingCompletedAt: day.profile?.onboardingCompletedAt)
        // The other Apple Health workouts (swimming, HIIT, sport...) count too, as in Stats.
        let extra = await environment.activities?.loadSessions(from: start, to: end, excluding: sessions) ?? []
        load = LoadCardContent.make(TrainingLoad.acwr(
            sessions: sessions.filter { $0.startedAt >= loadStart }, extra: extra.filter { $0.date >= loadStart },
            historyStart: historyStart, now: now, calendar: calendar))
        deloadOffer = Deload.offer(sessions: sessions, extra: extra, historyStart: historyStart, profile: day.profile,
                                   block: day.program?.block, now: now, calendar: calendar)
    }

    /// Shows a score the Today tab just wrote, and the session it adjusts.
    func applyWritten(_ recovery: DailyRecovery) {
        scoreEpoch += 1
        scoreFailed = false
        apply(.scored(recovery))
        show(session?.rescored(recovery) ?? TodaySession(plannedDay: .noProgram, recovery: recovery))
    }

    var scoredToday: DailyRecovery? {
        if case .scored(let recovery) = score { recovery } else { nil }
    }

    private func show(_ session: TodaySession) {
        self.session = session
        card = SessionCardState.make(session: session, score: score, directory: directory, done: live.done,
                                     runDone: live.runDone, inProgressTitle: live.inProgressTitle,
                                     programID: profile?.activeProgramID, paceSource: live.paceSource)
        updateWhy()
    }

    /// The « Pourquoi » screen follows the day's score and the session it adjusts; without a score, it disappears and closes.
    private func updateWhy() {
        guard let recovery = scoredToday, let session else {
            why = nil
            isShowingWhy = false
            return
        }
        let loads = LoadPreview.adjustments(session: session, recovery: recovery, checkIn: todayCheckIn, profile: profile, reading: live,
                                            directory: directory, now: environment.now(), calendar: environment.calendar,
                                            painReturns: painReturns(in: live.recent))
        why = WhyContent.make(recovery: recovery, session: session, checkIn: todayCheckIn, directory: directory,
                               loadAdjustments: loads, progress: whyProgress, sleepGoalMinutes: SleepGoal.minutes(of: profile),
                               insight: insight, runPace: cardPaceTarget, adaptationEnabled: profile?.adaptationEnabled ?? true,
                               calendar: environment.calendar)
    }

    /// The card's session, as seen by the « Pourquoi » screen.
    private var whyProgress: WhyContent.Progress {
        switch card {
        case .inProgress: .inProgress
        case .done: .done
        default: .toStart
        }
    }

    private func resetCheckInOnNewDay(_ now: Date) {
        let day = environment.calendar.startOfDay(for: now)
        if let lastRefreshDay, lastRefreshDay != day {
            checkIn.selection = [:]
            feeling.selection = [:]
        }
        lastRefreshDay = day
    }

    /// A score computed on another day does not pass for today's: without it, the card says the calculation failed.
    private func dropScoreOfAnotherDay() {
        guard let shown = scoredToday, !environment.calendar.isDate(shown.day, inSameDayAs: environment.now()) else { return }
        score = nil
        factors = []
        marker = nil
    }

    private func apply(_ updated: TodayScore) {
        score = updated
        if case .scored(let recovery) = updated {
            factors = FactorFormatter.displays(for: recovery)
            marker = FactorFormatter.marker(for: recovery)
            reportScoreViewed(day: recovery.day)
        } else {
            factors = []
            marker = nil
        }
    }
}
