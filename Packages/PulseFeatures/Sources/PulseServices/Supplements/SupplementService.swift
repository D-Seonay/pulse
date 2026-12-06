import Foundation
import PulseDomain
import Synchronization

/// Les compléments du jour, vus par l'écran Compléments, la carte de l'accueil et celle du récap.
public struct SupplementOverview: Sendable, Equatable {
    /// Minuit local du jour lu.
    public var day: Date
    /// Les compléments dus ce jour-là, par moment puis par heure.
    public var items: [SupplementDueItem]
    /// Tous les compléments non archivés, par ordre, dus ou non ce jour-là.
    public var supplements: [Supplement]
    public var regularity: [UUID: SupplementRegularity]
    public var advice: [SupplementAdvice]
    /// Les compléments archivés, par ordre : ils peuvent revenir dans la liste.
    public var archived: [Supplement]
    /// L'heure habituelle d'endormissement, en minutes après minuit ; `nil` sous 5 nuits dans les 14 derniers jours.
    public var habitualBedtimeMinutes: Int?
    /// Les compléments « au coucher » qui suivent les nuits, pour l'interrupteur du formulaire.
    public var followingNights: Set<UUID>
    /// Le poids des calculs (tendance, dernière pesée ou profil), en kilos ; `nil` sans poids connu. Il fait la dose des
    /// compléments selon le poids (#182), déjà appliquée à `items`, `supplements` et `archived`.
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

    /// La prochaine prise : le premier complément dû et non pris, par heure prévue puis par ordre.
    public var next: SupplementDueItem? {
        items.filter { !$0.isTaken }.min { lhs, rhs in
            lhs.plannedMinutes != rhs.plannedMinutes ? lhs.plannedMinutes < rhs.plannedMinutes
                : lhs.supplement.order < rhs.supplement.order
        }
    }

    /// Les compléments dont le stock suivi est au seuil d'alerte ou en dessous.
    public var lowStock: [Supplement] {
        supplements.filter(\.isLowOnStock)
    }

    /// Les compléments « autour de la séance » du jour, pour la carte du récap.
    public var workoutItems: [SupplementDueItem] {
        items.filter { $0.moment == .workout }
    }
}

extension Supplement {
    /// Le stock est suivi, a un seuil, et l'atteint.
    public var isLowOnStock: Bool {
        guard let stockDoses, let lowStockThreshold else { return false }
        return stockDoses <= lowStockThreshold
    }
}

/// Le seul chemin vers les compléments (spec M5 §5) : lecture du jour, enregistrement, prise et décoche avec le stock et Apple
/// Santé, rappels. Les prises et décoches passent l'une après l'autre par une même file : une notification et l'écran ne
/// comptent jamais une prise deux fois.
public final class SupplementService: Sendable {
    /// Les prises non écrites dans Apple Santé sont réessayées sur 7 jours.
    static let healthRetryDays = 7

    let supplements: any SupplementRepository
    private let programs: any ProgramRepository
    private let profiles: any ProfileRepository
    private let workouts: any WorkoutRepository
    /// La semaine datée : un déplacement du Planning change les jours d'entraînement des compléments (spec M6 §4).
    private let scheduledDays: (any ScheduledDayRepository)?
    private let reminders: (any SupplementReminderScheduling)?
    let health: (any SupplementHealthWriting)?
    /// L'heure habituelle d'endormissement, lue dans le cache local d'Apple Santé ; `nil` : les compléments « au coucher » gardent
    /// leur heure fixe.
    private let bedtime: HabitualBedtimeReader?
    /// « Suivre mes nuits », par complément et par appareil.
    private let bedtimeStore: (any SupplementBedtimeStore)?
    /// Les pesées, pour le poids des doses selon le poids (#182) ; `nil` : le poids du profil.
    private let measurements: (any BodyMeasurementRepository)?
    let calendar: Calendar
    let now: @Sendable () -> Date
    let queue = SerialTaskQueue()
    /// Ce que chaque prise de cette session a réellement retiré du stock quand ce n'est pas une dose entière (stock déjà à zéro,
    /// ou moins d'une dose restante) : la décoche ne remonte que cela (#208). Gardé en mémoire seulement : après une relance,
    /// une décoche remonte une dose, comme avant.
    let stockTaken = Mutex<[UUID: Double]>([:])
    /// La file des poses de rappels, distincte de celle des prises, et le rang du dernier calcul : seul celui-ci est posé.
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

    // MARK: - Lecture

    /// Les compléments d'aujourd'hui, leur régularité et les conseils, la dose selon le poids calculée avec le poids du jour.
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

    // MARK: - Enregistrement

    /// Enregistre le complément, créé ou modifié, et replanifie les rappels. `followsNights` règle « Suivre mes nuits » sur cet
    /// appareil (vrai seulement pour un complément « au coucher ») ; `nil` le laisse tel quel.
    public func save(_ supplement: Supplement, followsNights: Bool? = nil) async throws {
        var stamped = supplement
        stamped.updatedAt = now()
        try await supplements.save(stamped)
        // Après l'enregistrement : un échec ne laisse pas le réglage changé pour un complément resté tel quel.
        if let followsNights {
            bedtimeStore?.setFollowsNights(followsNights && supplement.timing == .bedtime, for: supplement.id)
        }
        await rescheduleReminders()
    }

    /// Archive le complément : il sort de la liste et des rappels, ses prises restent dans l'export.
    public func archive(id: UUID) async throws {
        try await setArchived(true, id: id)
    }

    /// Désarchive le complément : il revient dans la liste à sa place, et ses rappels sont replanifiés comme à la création.
    public func unarchive(id: UUID) async throws {
        try await setArchived(false, id: id)
    }

    private func setArchived(_ isArchived: Bool, id: UUID) async throws {
        guard var supplement = try await supplements.supplements(includeArchived: true).first(where: { $0.id == id }),
              supplement.isArchived != isArchived else { return }
        supplement.isArchived = isArchived
        try await save(supplement)
    }

    /// L'ordre d'un nouveau complément : après le dernier.
    public func nextOrder() async throws -> Int {
        (try await supplements.supplements(includeArchived: true).map(\.order).max() ?? -1) + 1
    }

    // MARK: - Prise

    /// Coche le complément pour `day` (aujourd'hui par défaut). Faux s'il était déjà pris ce jour-là ou n'existe plus. La prise
    /// est horodatée maintenant, ou à la dernière minute du jour quand l'action d'un rappel de la veille arrive après minuit.
    @discardableResult
    public func take(supplementID: UUID, day: Date? = nil) async throws -> Bool {
        // Le poids se lit une fois : il fait la dose de la prise et celle des rappels replanifiés.
        let weight = await currentWeightKg()
        let taken = try await queue.run { try await self.recordIntake(supplementID: supplementID, day: day, weightKg: weight) }
        if taken { await rescheduleReminders(weightKg: weight) }
        return taken
    }

    /// Décoche le complément pour `day` : la dernière prise du jour est supprimée, avec son échantillon Apple Santé, et le
    /// stock remonte de ce que la prise lui avait retiré : une dose, ou rien si le stock était déjà à zéro.
    public func untake(supplementID: UUID, day: Date? = nil) async throws {
        let removed = try await queue.run { try await self.removeIntake(supplementID: supplementID, day: day) }
        if removed { await rescheduleReminders() }
    }

    // MARK: - Rappels

    /// Recalcule tous les rappels des 14 prochains jours. Une lecture qui échoue laisse les rappels en place.
    public func rescheduleReminders() async {
        await rescheduleReminders(weightKg: await currentWeightKg())
    }

    /// Les rappels, avec le poids déjà lu. Le calcul passe par la file des prises (#216) : il ne lit jamais entre une prise et
    /// son enregistrement. La pose des notifications, plus lente, se fait hors de cette file, dans la sienne : un « Pris »
    /// touché pendant la pose n'attend pas. Seul le calcul le plus récent est posé : un calcul d'avant une prise ne repose pas
    /// le rappel qu'elle vient de retirer.
    private func rescheduleReminders(weightKg: Double?) async {
        guard let reminders else { return }
        // Les files ne lèvent que ce que lève l'opération, et celles-ci ne lèvent pas.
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

    // MARK: - Interne

    /// Les compléments, les prises des 30 derniers jours, les jours d'entraînement du programme actif avec les déplacements de la
    /// semaine datée sur la régularité et les rappels, les séances des 60 derniers jours, et l'heure habituelle d'endormissement
    /// des 14 dernières nuits (recalculée à chaque fois, jamais enregistrée). Les compléments selon le poids y ont la dose de
    /// `weightKg`.
    private func loadSchedule(weightKg: Double?) async throws -> SupplementSchedule {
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
    /// Le poids des doses selon le poids : celui des autres calculs de Pulse (tendance des pesées des 30 derniers jours, sinon
    /// la dernière pesée, sinon le poids du profil) ; sans dépôt de pesées, le poids du profil.
    private func currentWeightKg() async -> Double? {
        guard let measurements else { return (try? await profiles.load())?.weightKg }
        return await ProfileWeightSync.currentWeight(measurements: measurements, profiles: profiles, now: now(), calendar: calendar)
    }

    /// Les lignes de la semaine datée de `from` à la fin de l'horizon des rappels ; aucune si leur lecture échoue : les jours
    /// suivent alors la semaine type.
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
