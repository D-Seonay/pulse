import Foundation
import PulseDomain
import Synchronization

/// Today's supplements, as seen by the Supplements screen, the Today tab card and the recap card.
public struct SupplementOverview: Sendable, Equatable {
    /// Local midnight of the day read.
    public var day: Date
    /// The supplements due that day, by moment then by time.
    public var items: [SupplementDueItem]
    /// All non-archived supplements, in order, due that day or not.
    public var supplements: [Supplement]
    public var regularity: [UUID: SupplementRegularity]
    public var advice: [SupplementAdvice]
    /// The archived supplements, in order: they can come back in the list.
    public var archived: [Supplement]
    /// The usual bedtime, in minutes after midnight; `nil` under 5 nights in the last 14 days.
    public var habitualBedtimeMinutes: Int?
    /// The « au coucher » supplements that follow the nights, for the form's switch.
    public var followingNights: Set<UUID>
    /// The weight used for calculations (trend, latest weigh-in or profile), in kilograms; `nil` with no known weight. It sets the
    /// dose of weight-based supplements (#182), already applied to `items`, `supplements` and `archived`.
    public var weightKg: Double?

    public init(day: Date, items: [SupplementDueItem], supplements: [Supplement], regularity: [UUID: SupplementRegularity],
                advice: [SupplementAdvice], archived: [Supplement] = [], habitualBedtimeMinutes: Int? = nil,
                followingNights: Set<UUID> = [], weightKg: Double? = nil) {
        self.day = day
        self.items = items
        self.supplements = supplements
        self.regularity = regularity
        self.advice = advice
        self.archived = archived
        self.habitualBedtimeMinutes = habitualBedtimeMinutes
        self.followingNights = followingNights
        self.weightKg = weightKg
    }

    public static func empty(day: Date) -> SupplementOverview {
        SupplementOverview(day: day, items: [], supplements: [], regularity: [:], advice: [])
    }

    public var takenCount: Int { items.filter(\.isTaken).count }
    public var dueCount: Int { items.count }

    /// The next intake: the first supplement that is due and not taken, by planned time then by order.
    public var next: SupplementDueItem? {
        items.filter { !$0.isTaken }.min { lhs, rhs in
            lhs.plannedMinutes != rhs.plannedMinutes ? lhs.plannedMinutes < rhs.plannedMinutes
                : lhs.supplement.order < rhs.supplement.order
        }
    }

    /// The supplements whose tracked stock is at the alert threshold or below.
    public var lowStock: [Supplement] {
        supplements.filter(\.isLowOnStock)
    }

    /// The « autour de la séance » supplements of the day, for the recap card.
    public var workoutItems: [SupplementDueItem] {
        items.filter { $0.moment == .workout }
    }
}

extension Supplement {
    /// The stock is tracked, has a threshold, and reaches it.
    public var isLowOnStock: Bool {
        guard let stockDoses, let lowStockThreshold else { return false }
        return stockDoses <= lowStockThreshold
    }
}

/// The only path to supplements (spec M5 §5): reading the day, saving, intake and uncheck with stock and Apple Health,
/// reminders. Intakes and unchecks go one after the other through the same queue: a notification and the screen never count
/// an intake twice.
public final class SupplementService: Sendable {
    /// Intakes not written to Apple Health are retried over 7 days.
    static let healthRetryDays = 7

    let supplements: any SupplementRepository
    private let programs: any ProgramRepository
    private let profiles: any ProfileRepository
    private let workouts: any WorkoutRepository
    /// The dated week: moving a day in Planning changes the training days of supplements (spec M6 §4).
    private let scheduledDays: (any ScheduledDayRepository)?
    private let reminders: (any SupplementReminderScheduling)?
    let health: (any SupplementHealthWriting)?
    /// The usual bedtime, read from the local Apple Health cache; `nil`: the « au coucher » supplements keep their fixed time.
    private let bedtime: HabitualBedtimeReader?
    /// « Suivre mes nuits », per supplement and per device.
    private let bedtimeStore: (any SupplementBedtimeStore)?
    /// The weigh-ins, for the weight of weight-based doses (#182); `nil`: the profile weight.
    private let measurements: (any BodyMeasurementRepository)?
    let calendar: Calendar
    let now: @Sendable () -> Date
    let queue = SerialTaskQueue()
    /// What each intake of this session actually removed from stock when it is not a whole dose (stock already at zero, or less
    /// than one dose left): unchecking only puts back that amount (#208). Kept in memory only: after a relaunch, an uncheck puts
    /// back one dose, as before.
    let stockTaken = Mutex<[UUID: Double]>([:])
    /// The queue for posting reminders, separate from the intakes queue, and the rank of the last computation: only that one is posted.
    private let reminderPosts = SerialTaskQueue()
    private let reminderRank = Mutex(0)

    public init(supplements: any SupplementRepository, programs: any ProgramRepository, profiles: any ProfileRepository,
                workouts: any WorkoutRepository, reminders: (any SupplementReminderScheduling)?,
                health: (any SupplementHealthWriting)?, scheduledDays: (any ScheduledDayRepository)? = nil,
                bedtime: HabitualBedtimeReader? = nil, bedtimeStore: (any SupplementBedtimeStore)? = nil,
                measurements: (any BodyMeasurementRepository)? = nil, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.supplements = supplements
        self.programs = programs
        self.profiles = profiles
        self.workouts = workouts
        self.scheduledDays = scheduledDays
        self.reminders = reminders
        self.health = health
        self.bedtime = bedtime
        self.bedtimeStore = bedtimeStore
        self.measurements = measurements
        self.calendar = calendar
        self.now = now
    }

    // MARK: - Reading

    /// Today's supplements, their regularity and the tips, with the weight-based dose computed from today's weight.
    public func overview() async throws -> SupplementOverview {
        let weight = await currentWeightKg()
        let schedule = try await loadSchedule(weightKg: weight)
        let today = calendar.startOfDay(for: now())
        let items = schedule.items(on: today)
        let regularity = Dictionary(uniqueKeysWithValues: schedule.supplements.map {
            ($0.id, SupplementRegularity.compute(for: $0, schedule: schedule, today: today))
        })
        let archived = try await supplements.supplements(includeArchived: true).filter(\.isArchived)
            .map { $0.resolvingDose(weightKg: weight) }
        return SupplementOverview(day: today, items: items, supplements: schedule.supplements, regularity: regularity,
                                  advice: SupplementCatalog.advice(for: items), archived: archived,
                                  habitualBedtimeMinutes: schedule.habitualBedtimeMinutes,
                                  followingNights: schedule.followingNights, weightKg: weight)
    }

    // MARK: - Saving

    /// Saves the supplement, created or edited, and reschedules the reminders. `followsNights` sets « Suivre mes nuits » on this
    /// device (true only for an « au coucher » supplement); `nil` leaves it as is.
    public func save(_ supplement: Supplement, followsNights: Bool? = nil) async throws {
        var stamped = supplement
        stamped.updatedAt = now()
        try await supplements.save(stamped)
        // After saving: a failure does not leave the setting changed for a supplement that stayed as it was.
        if let followsNights {
            bedtimeStore?.setFollowsNights(followsNights && supplement.timing == .bedtime, for: supplement.id)
        }
        await rescheduleReminders()
    }

    /// Archives the supplement: it leaves the list and the reminders, its intakes stay in the export.
    public func archive(id: UUID) async throws {
        try await setArchived(true, id: id)
    }

    /// Unarchives the supplement: it comes back in the list at its place, and its reminders are rescheduled as at creation.
    public func unarchive(id: UUID) async throws {
        try await setArchived(false, id: id)
    }

    private func setArchived(_ isArchived: Bool, id: UUID) async throws {
        guard var supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == id }),
              supplement.isArchived != isArchived else { return }
        supplement.isArchived = isArchived
        try await save(supplement)
    }

    /// The order of a new supplement: after the last one.
    public func nextOrder() async throws -> Int {
        (try await supplements.supplements(includeArchived: true).map(\.order).max() ?? -1) + 1
    }

    // MARK: - Intake

    /// Checks the supplement for `day` (today by default). False if it was already taken that day or no longer exists. The intake
    /// is timestamped now, or at the last minute of the day when a reminder action from the day before arrives after midnight.
    @discardableResult
    public func take(supplementID: UUID, day: Date? = nil) async throws -> Bool {
        // The weight is read once: it sets the dose of the intake and that of the rescheduled reminders.
        let weight = await currentWeightKg()
        let taken = try await queue.run { try await self.recordIntake(supplementID: supplementID, day: day, weightKg: weight) }
        if taken { await rescheduleReminders(weightKg: weight) }
        return taken
    }

    /// Unchecks the supplement for `day`: the last intake of the day is deleted, with its Apple Health sample, and the stock goes
    /// back up by what the intake had removed from it: one dose, or nothing if the stock was already at zero.
    public func untake(supplementID: UUID, day: Date? = nil) async throws {
        let removed = try await queue.run { try await self.removeIntake(supplementID: supplementID, day: day) }
        if removed { await rescheduleReminders() }
    }

    /// Notes afterwards an intake taken at `takenAt`, from the detail screen: a forgotten day of the last 30. The intake keeps that
    /// time, removes a dose from the stock and goes to Apple Health at that time. False if the supplement was already taken that
    /// day or no longer exists, or if `takenAt` is in the future or before the 30 days of the detail screen.
    @discardableResult
    public func take(supplementID: UUID, at takenAt: Date) async throws -> Bool {
        let weight = await currentWeightKg()
        let taken = try await queue.run { try await self.recordPastIntake(supplementID: supplementID, at: takenAt, weightKg: weight) }
        if taken { await rescheduleReminders(weightKg: weight) }
        return taken
    }

    /// Deletes one intake of the last 30 days, from « Dernières prises »: like unchecking, its Apple Health sample goes and the
    /// stock gets back what it had removed. Does nothing if the intake no longer exists.
    public func deleteIntake(id: UUID) async throws {
        let removed = try await queue.run { try await self.removeIntake(id: id) }
        if removed { await rescheduleReminders() }
    }

    // MARK: - Reminders

    /// Recomputes all reminders for the next 14 days. A read that fails leaves the reminders in place.
    public func rescheduleReminders() async {
        await rescheduleReminders(weightKg: await currentWeightKg())
    }

    /// The reminders, with the weight already read. The computation goes through the intakes queue (#216): it never reads between
    /// an intake and its saving. Posting the notifications, which is slower, happens outside that queue, in its own: a « Pris »
    /// tapped during posting does not wait. Only the most recent computation is posted: a computation from before an intake does
    /// not post again the reminder it just removed.
    private func rescheduleReminders(weightKg: Double?) async {
        guard let reminders else { return }
        // The queues only throw what the operation throws, and these do not throw.
        let computed = try? await queue.run { () -> (rank: Int, reminders: [SupplementReminder])? in
            guard let schedule = try? await self.loadSchedule(weightKg: weightKg) else { return nil }
            let enabled = (try? await self.profiles.load())?.supplementRemindersEnabled ?? true
            let planned = SupplementReminderPlanner.reminders(schedule: schedule, now: self.now(), enabled: enabled)
            return (self.reminderRank.withLock { rank in rank += 1; return rank }, planned)
        }
        guard let computed else { return }
        try? await reminderPosts.run {
            guard self.reminderRank.withLock({ $0 }) == computed.rank else { return }
            await reminders.replaceSupplementReminders(with: computed.reminders)
        }
    }

    // MARK: - Internal

    /// The supplements, the intakes of the last 30 days, the training days of the active program with the dated week's moves for
    /// regularity and reminders, the sessions of the last 60 days, and the usual bedtime over the last 14 nights (recomputed
    /// each time, never stored). Weight-based supplements get the dose of `weightKg`.
    func loadSchedule(weightKg: Double?) async throws -> SupplementSchedule {
        let now = now()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let intakesStart = calendar.date(byAdding: .day, value: -SupplementRegularity.windowDays, to: today) ?? today
        let sessionsStart = calendar.date(byAdding: .day, value: -SupplementSchedule.habitualWindowDays, to: today) ?? today
        let profile = try await profiles.load()
        let program = try await profile?.activeProgramID.asyncFlatMap { try await programs.program(id: $0) }
        return SupplementSchedule(supplements: try await supplements.supplements(includeArchived: false)
                                      .map { $0.resolvingDose(weightKg: weightKg) },
                                  intakes: try await supplements.intakes(from: intakesStart, to: tomorrow),
                                  trainingWeekdays: SupplementSchedule.trainingWeekdays(of: program),
                                  plannedTrainingDays: SupplementSchedule.plannedTrainingDays(
                                      of: program, overrides: await overrides(from: intakesStart, today: today), calendar: calendar),
                                  sessions: try await workouts.sessions(from: sessionsStart, to: tomorrow),
                                  habitualBedtimeMinutes: await bedtime?.minutes(now: now),
                                  followingNights: bedtimeStore?.followingNights ?? [], calendar: calendar)
    }
}

extension SupplementService {
    /// The weight for weight-based doses: the one used by the other Pulse calculations (weigh-in trend of the last 30 days,
    /// otherwise the latest weigh-in, otherwise the profile weight); without a weigh-in repository, the profile weight.
    private func currentWeightKg() async -> Double? {
        guard let measurements else { return (try? await profiles.load())?.weightKg }
        return await ProfileWeightSync.currentWeight(measurements: measurements, profiles: profiles, now: now(), calendar: calendar)
    }

    /// The dated week rows from `from` to the end of the reminders horizon; none if reading them fails: the days then follow the
    /// template week.
    private func overrides(from start: Date, today: Date) async -> [ScheduledDay] {
        guard let scheduledDays,
              let end = calendar.date(byAdding: .day, value: SupplementReminderPlanner.horizonDays + 1, to: today) else { return [] }
        return (try? await scheduledDays.days(from: start, to: end)) ?? []
    }
}

private extension Optional {
    func asyncFlatMap<T>(_ transform: (Wrapped) async throws -> T?) async rethrows -> T? {
        guard let value = self else { return nil }
        return try await transform(value)
    }
}
