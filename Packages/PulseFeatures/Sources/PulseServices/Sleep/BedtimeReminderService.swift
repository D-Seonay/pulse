import Foundation
import PulseContent
import PulseDomain

/// Reads the profile, the nights in the Apple Health cache and the planning, and hands the bedtime reminders back to the planner.
/// The habitual wake times are recomputed each time and never written. Recomputations run one after the other: each one reads the
/// profile and replaces the reminders in one go, so a reminder disabled meanwhile is not overwritten by an older recomputation.
public struct BedtimeReminderService: Sendable {
    private let profiles: any ProfileRepository
    private let programs: any ProgramRepository
    private let scheduledDays: (any ScheduledDayRepository)?
    private let bedtime: HabitualBedtimeReader
    private let reminders: any BedtimeReminderScheduling
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let queue = SerialTaskQueue()

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, scheduledDays: (any ScheduledDayRepository)?,
                bedtime: HabitualBedtimeReader, reminders: any BedtimeReminderScheduling, calendar: Calendar,
                now: @escaping @Sendable () -> Date) {
        self.profiles = profiles
        self.programs = programs
        self.scheduledDays = scheduledDays
        self.bedtime = bedtime
        self.reminders = reminders
        self.calendar = calendar
        self.now = now
    }

    /// Recomputes the reminders of the next seven evenings, and the previous evening's while it has not rung. An unreadable profile
    /// leaves the pending reminders in place; a disabled reminder or one without a recommended bedtime removes them (empty list).
    public func reschedule() async {
        try? await queue.run { await self.replaceReminders() }
    }

    /// Today's sleep plan; `nil` if the profile is unreadable.
    public func plan() async -> SleepPlan? {
        guard let (profile, nights) = await load(now: now()) else { return nil }
        return SleepPlan(profile: profile, wokeUp: nights.map(\.wokeUp), calendar: calendar)
    }

    // MARK: - Internal

    /// A run is announced by its type (a run made easy by the heavy legs rule, as an easy outing), strength training by the name of
    /// the day.
    private func replaceReminders() async {
        let now = now()
        guard let (profile, nights) = await load(now: now) else { return }
        let plan = SleepPlan(profile: profile, wokeUp: nights.map(\.wokeUp), calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let routine = plan.reminderEnabled ? await routine(of: profile, today: today) : nil
        let planned = BedtimeReminderPlanner.reminders(
            plan: plan,
            nightAsleepMinutes: { day in nights.first { calendar.isDate($0.day, inSameDayAs: day) }?.asleepMinutes },
            sleepDebtMinutes: { day in
                SleepDebtWindow.minutes(endingAt: day, nights: nights, goalMinutes: plan.goalMinutes, calendar: calendar)
            },
            sessionName: { day in
                routine.flatMap { TodayPlanner.routineDay(of: $0.program, on: day, calendar: calendar, overrides: $0.overrides) }
                    .map { $0.runType?.localizedName ?? $0.name }
            },
            now: now, calendar: calendar)
        await reminders.replaceBedtimeReminders(with: planned)
    }

    /// The profile (possibly absent) and the last 14 nights; `nil` if the profile is unreadable.
    private func load(now: Date) async -> (UserProfile?, [NightSleep])? {
        let profile: UserProfile?
        do {
            profile = try await profiles.load()
        } catch {
            return nil
        }
        return (profile, await bedtime.nights(now: now))
    }

    /// The active program and the rows of the week dated from today to D+8 (the days after the scheduled evenings). An unreadable
    /// program or rows give reminders without a session.
    private func routine(of profile: UserProfile?, today: Date) async -> (program: Program, overrides: [ScheduledDay])? {
        guard let id = profile?.activeProgramID, let program = try? await programs.program(id: id) else { return nil }
        guard let scheduledDays else { return (program, []) }
        guard let end = calendar.date(byAdding: .day, value: BedtimeReminderPlanner.horizonEvenings + 1, to: today),
              let overrides = try? await scheduledDays.days(from: today, to: end) else { return nil }
        return (program, overrides)
    }
}
