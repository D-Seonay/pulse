import Foundation
import PulseDomain
import PulseRecoveryEngine
import Synchronization

/// The only pass that reads Apple Health, updates today's score, describes the session, publishes the widget snapshot and,
/// in the background, sends the morning notification. The Today screen (foreground) and the Apple Health delivery
/// (background) both call it: its operations go one after the other through the same queue,
/// so that two deliveries close together do not announce the same score twice. Planning writes go through it too.
public final class DayRefresher: Sendable {
    public enum Origin: Sendable {
        case foreground, background
    }

    private let profiles: any ProfileRepository
    private let programs: any ProgramRepository
    private let recovery: any RecoveryRepository
    /// The Apple Health nights: Today reads with the same instance, to share the storage of the windows read (#278).
    public let nightHistory: NightHistory
    private let scores: DailyScoreService
    private let widgets: any WidgetPublishing
    private let notifications: any NotificationScheduling
    private let activity: any DayActivityLog
    /// The dated week: its moves change today's session (spec M6 §4).
    private let scheduledDays: (any ScheduledDayRepository)?
    /// The Apple Health runs and bike rides, read after the nights (spec M6 §3).
    private let workoutHistory: WorkoutHistory?
    /// The Apple Health weight and body fat, read right after the workouts (spec M7 §14).
    private let bodyHistory: BodyHistory?
    /// The anti-interference rules, applied after the workouts are read (spec M6 §9).
    private let antiInterference: AntiInterferenceService?
    /// The streak, the week and the load published with the widget snapshot (spec M6 §11).
    private let planning: PlanningService?
    /// Moving the Apple Health values left in the synced store, before any read (spec M8 §5.2).
    private let relocation: (any HealthDataRelocating)?
    /// The best segments of Pulse runs, computed once per run for the records (5 km, 10 km, half marathon).
    private let runBestEfforts: RunBestEffortIndex?
    /// The pains in progress (#245): today's exercises that load a painful area are replaced or
    /// removed, without touching the saved program.
    private let pains: PainService?
    /// The cycle phase, read when « Tenir compte de mon cycle » is on (#243).
    private let cycle: CycleTracking?
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    /// The queue of the pass operations. It is the queue of the `planning` writes when it is provided: a move or a
    /// refusal in Planning waits for the current pass to end, and the next pass waits for the move to end.
    private let queue: SerialTaskQueue
    /// True after a full erase, as long as no profile has finished onboarding: a pass then neither reads Apple
    /// Health nor republishes the widget (spec M4 §20).
    private let erased = Mutex(false)

    /// What the program plans: `display` is for the screen, `forScore` for today's score, `nil` when the profile or the program
    /// could not be read, so that the score keeps the adjustments already saved.
    private struct DayPlan {
        var display: PlannedDay
        var forScore: PlannedDay?
        /// True during an accepted deload week (spec M6 §10).
        var deload = false
        /// What the pains in progress changed in the planned day, already applied to `display` and `forScore` (#245).
        var painChanges: [PainChange] = []
        /// The block week of the active program (#247).
        var block: BlockToday?
        /// The active program, read again, for Today (block and end-of-block card).
        var program: Program?
    }

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, recovery: any RecoveryRepository,
                nightHistory: NightHistory, scores: DailyScoreService, widgets: any WidgetPublishing,
                notifications: any NotificationScheduling, activity: any DayActivityLog,
                scheduledDays: (any ScheduledDayRepository)? = nil, workoutHistory: WorkoutHistory? = nil,
                bodyHistory: BodyHistory? = nil, antiInterference: AntiInterferenceService? = nil,
                planning: PlanningService? = nil, relocation: (any HealthDataRelocating)? = nil,
                runBestEfforts: RunBestEffortIndex? = nil, pains: PainService? = nil, cycle: CycleTracking? = nil,
                calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.profiles = profiles
        self.programs = programs
        self.recovery = recovery
        self.nightHistory = nightHistory
        self.scores = scores
        self.widgets = widgets
        self.notifications = notifications
        self.activity = activity
        self.scheduledDays = scheduledDays
        self.workoutHistory = workoutHistory
        self.bodyHistory = bodyHistory
        self.antiInterference = antiInterference
        self.planning = planning
        self.queue = planning?.writes ?? SerialTaskQueue()
        self.relocation = relocation
        self.runBestEfforts = runBestEfforts
        self.pains = pains
        self.cycle = cycle
        self.calendar = calendar
        self.now = now
    }

    /// Reads Apple Health, updates the score and publishes the snapshot. In the foreground, records the app opening and removes
    /// the morning notification; in the background, announces the score only once a day. Does nothing until onboarding
    /// is finished; in the foreground, the same holds right after a full erase, until the new onboarding
    /// is finished.
    public func refresh(origin: Origin) async -> DayRefresh {
        // The queue only throws what the operation throws, and this one does not throw.
        let result = try? await queue.run { await self.pass(origin) }
        return result ?? .empty(profile: nil)
    }

    /// Saves today's check-in and republishes the snapshot, estimated.
    public func saveCheckIn(_ answers: CheckInAnswers) async throws -> DailyRecovery {
        try await queue.run {
            let now = self.now()
            let plan = await self.currentPlan(now: now)
            let saved = try await self.scores.saveCheckIn(answers, plannedDay: plan.forScore, now: now)
            await self.publish(saved, plan: plan)
            return saved
        }
    }

    /// Saves the « Séance d'origine » choice and republishes the snapshot, lightened or not.
    public func chooseOriginalSession(_ chosen: Bool) async throws -> DailyRecovery {
        try await queue.run {
            let now = self.now()
            let plan = await self.currentPlan(now: now)
            let saved = try await self.scores.chooseOriginalSession(chosen, now: now)
            await self.publish(saved, plan: plan)
            return saved
        }
    }

    /// Accepts (`true`) or refuses the proposed deload week (spec M6 §10); the decision holds until the following Sunday.
    public func decideDeload(_ accepted: Bool) async throws {
        try await queue.run {
            let now = self.now()
            try await self.profiles.update { profile in
                if accepted {
                    profile.deloadWeekStartedAt = now
                } else {
                    profile.deloadDeclinedAt = now
                }
                profile.updatedAt = now
            }
        }
    }

    /// Restarts the finished block of program `programID` (#247): same length, starting today's Monday if today is a Monday,
    /// otherwise the next Monday. Returns the saved block; `nil` for an unknown program or one without a block.
    @discardableResult
    public func relaunchBlock(programID: UUID) async throws -> TrainingBlock? {
        try await queue.run {
            guard var program = try await self.programs.program(id: programID), let block = program.block else { return nil }
            let now = self.now()
            program.block = block.relaunched(on: now, calendar: self.calendar)
            program.updatedAt = now
            try await self.programs.save(program)
            return program.block
        }
    }

    /// Erases everything with `eraser`, in the queue: after the current pass, and before the next one.
    public func eraseEverything(using eraser: any DataEraser, options: EraseOptions) async throws {
        try await queue.run {
            try await eraser.eraseEverything(options: options)
            self.erased.withLock { $0 = true }
        }
    }

    // MARK: - Internals

    private func pass(_ origin: Origin) async -> DayRefresh {
        let now = now()
        let (profile, profileReadFailed) = await loadProfile()
        let onboarded = profile?.onboardingCompletedAt != nil
        let erasedSinceOnboarding = erased.withLock { flag in
            if onboarded { flag = false }
            return flag
        }
        if !onboarded, origin == .background || (erasedSinceOnboarding && !profileReadFailed) {
            return .empty(profile: profile)
        }
        if origin == .foreground {
            activity.markOpened(at: now)
            await notifications.cancelMorningScore()
        }
        // iCloud can bring old rows back down at any time: we move them before reading. A failure does not hold back the pass.
        _ = try? await relocation?.relocate()
        // The cycle phase, with the setting on; a read that fails (iPhone locked in the background) keeps the usual computation.
        // Read before the nights: the luteal baseline may need nights older than the usual 60 (#278).
        let cycleRead = await cycle?.read(at: now)
        let cycleContext = cycleRead?.context
        let history = await nightHistory.refresh(now: now, cycle: cycleContext)
        // Nights saved before the stages get them if their total has not changed; a failure does not hold back the pass.
        try? await recovery.backfillSleepStages(history.nights)
        await workoutHistory?.refresh(now: now)
        await bodyHistory?.refresh(now: now)
        // A week that cannot be read stays as it is: today's session follows the rows already written.
        try? await antiInterference?.apply(nights: history.nights)
        let plan = await plan(for: profile, readFailed: profileReadFailed, now: now)
        let plannedDay = plan.display
        // A missing profile gets the default goal; a profile that cannot be read keeps the score already saved.
        let sleepGoal = profileReadFailed ? nil : SleepGoal.minutes(of: profile)
        // The older luteal nights only serve the luteal baseline: the other baselines keep their windows.
        let score = try? await scores.update(nights: history.cycleNights + history.nights, plannedDay: plan.forScore,
                                             sleepGoalMinutes: sleepGoal, cycle: cycleContext,
                                             holdsFreeze: cycleRead == .unreadable, now: now)
        let scored: DailyRecovery? = if case .scored(let recovery)? = score { recovery } else { nil }
        let session = TodaySession(plannedDay: plannedDay, recovery: scored, deload: plan.deload, painChanges: plan.painChanges,
                                   block: plan.block)
        // The widgets' mood and appearance follow the profile read, even without a score; a profile that cannot be read leaves the
        // ones already shared.
        if let profile {
            await widgets.publishTheme(profile.theme)
            await widgets.publishAppearance(profile.appearance)
        }
        if let scored {
            await widgets.publish(await snapshot(scored, session: session, profile: profile))
            if origin == .background, let profile {
                await notifyIfDue(scored, session: session, profile: profile, now: now)
            }
        }
        // The run records read this cache: a track that arrived from iCloud or a run from before the cache gets in here, after the
        // score and the widget, which do not wait for this computation.
        await runBestEfforts?.refresh(now: now)
        return DayRefresh(profile: profile, nights: history.nights, readAt: history.readAt, plannedDay: plannedDay, score: score,
                          session: session, checkIn: await checkIn(of: scored, now: now), program: plan.program,
                          cycle: cycleContext, cycleNights: history.cycleNights)
    }

    /// Announces the morning score if the rule allows it, then remembers the day so that the next delivery stays silent. A score
    /// without sleep is scheduled for later (#199): its time is remembered, and a later delivery can still replace it.
    private func notifyIfDue(_ scored: DailyRecovery, session: TodaySession, profile: UserProfile, now: Date) async {
        guard let announcement = MorningNotificationRule.announcement(
            recovery: scored, session: session, profile: profile, lastOpenedAt: activity.lastOpenedAt(),
            lastNotifiedDay: activity.lastNotifiedDay(), pendingAt: activity.pendingMorningScoreDate(), now: now,
            calendar: calendar) else { return }
        await notifications.scheduleMorningScore(announcement.message, at: announcement.fireDate)
        if let fireDate = announcement.fireDate {
            activity.markMorningScorePending(at: fireDate)
        } else {
            activity.markNotified(day: scored.day)
        }
    }

    private func publish(_ scored: DailyRecovery, plan: DayPlan) async {
        let session = TodaySession(plannedDay: plan.display, recovery: scored, deload: plan.deload, painChanges: plan.painChanges,
                                   block: plan.block)
        await widgets.publish(await snapshot(scored, session: session, profile: await loadProfile().profile))
    }

    /// Today's snapshot, with the streak, the week and the load when they can be read, and the profile's figure
    /// (the female one with no readable profile).
    private func snapshot(_ scored: DailyRecovery, session: TodaySession, profile: UserProfile?) async -> WidgetSnapshot {
        var snapshot = WidgetSnapshot(recovery: scored, session: session).adding(try? await planning?.widgetPlanning())
        snapshot.muscleMapFigure = MuscleMapFigure(sex: profile?.sex ?? .unspecified)
        return snapshot
    }

    /// The saved profile, and whether reading it failed: a missing profile is not an unreadable profile.
    private func loadProfile() async -> (profile: UserProfile?, readFailed: Bool) {
        do {
            return (try await profiles.load(), false)
        } catch {
            return (nil, true)
        }
    }

    /// What the active program of the saved profile plans at `now`.
    private func currentPlan(now: Date) async -> DayPlan {
        let (profile, readFailed) = await loadProfile()
        return await plan(for: profile, readFailed: readFailed, now: now)
    }

    private func plan(for profile: UserProfile?, readFailed: Bool, now: Date) async -> DayPlan {
        guard !readFailed else { return DayPlan(display: .noProgram, forScore: nil) }
        var program: Program?
        if let id = profile?.activeProgramID {
            do {
                program = try await programs.program(id: id)
            } catch {
                return DayPlan(display: .noProgram, forScore: nil)
            }
        }
        var planned = TodayPlanner.plan(program: program, on: now, calendar: calendar, overrides: await overrides(now: now))
        // The accepted early deload, or the block's planned deload week (#247).
        let deload = Deload.status(profile: profile, block: program?.block, now: now, calendar: calendar).isActive
        var painChanges: [PainChange] = []
        if let pains, case .strength(let day) = planned {
            let adjusted = pains.adjust(day, profile: profile, episodes: await pains.episodesOrNone())
            planned = .strength(adjusted.day)
            painChanges = adjusted.changes
        }
        return DayPlan(display: planned, forScore: planned, deload: deload, painChanges: painChanges,
                       block: BlockSchedule.today(block: program?.block, profile: profile, now: now, calendar: calendar),
                       program: program)
    }

    /// The rows of the dated week for today and the next 7 days; none if reading them fails.
    private func overrides(now: Date) async -> [ScheduledDay] {
        let today = calendar.startOfDay(for: now)
        guard let scheduledDays, let end = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }
        return (try? await scheduledDays.days(from: today, to: end)) ?? []
    }

    /// Today's check-in, as soon as there is a score: it makes the estimated score, or the feel answer added to the measured score.
    private func checkIn(of scored: DailyRecovery?, now: Date) async -> CheckIn? {
        guard scored != nil else { return nil }
        let day = calendar.startOfDay(for: now)
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return (try? await recovery.checkIns(from: day, to: next))?.first
    }
}
