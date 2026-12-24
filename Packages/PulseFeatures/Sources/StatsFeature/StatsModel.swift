import Foundation
import Observation
import PulseServices

/// The state of the Stats tab (spec M7 §5): the chosen view, the period and the six views computed for this period.
@MainActor
@Observable
public final class StatsModel {
    public private(set) var snapshot: StatsSnapshot?
    public private(set) var errorMessage: String?
    /// The number of failed reads: each failure, even with identical text, is announced to VoiceOver.
    public private(set) var failureCount = 0
    public private(set) var hasLoaded = false
    /// The fitness age, read again with the rest of the tab; `nil` before the first read. It does not depend on the period.
    public private(set) var fitnessAge: FitnessAgeReading?
    /// True when the last read of the fitness age (or the access request) failed: the card keeps its last state.
    public private(set) var fitnessAgeFailed = false
    /// True during the VO2 max access request: the button cannot be touched again.
    public private(set) var isAuthorizingFitnessAge = false
    /// The announcement of the year recap, in December and in January beyond 5 sessions; `nil`: no « Ton année » card.
    public private(set) var yearSummary: YearReviewSummary?
    public var view: StatsView = .load
    /// Changing the period reads the statistics again.
    public var period: StatsPeriod {
        didSet {
            guard period != oldValue else { return }
            reloadTask = Task { await read(everything: !hasLoaded) }
        }
    }

    @ObservationIgnored let environment: StatsEnvironment
    @ObservationIgnored private var isLoading = false
    /// A reload requested during a read (data changed): the read in progress redoes everything at the end. A period change
    /// during a read is read from the period itself.
    @ObservationIgnored private var needsReload = false
    /// The reload started by the last period change; the tests wait for it.
    @ObservationIgnored var reloadTask: Task<Void, Never>?

    public init(environment: StatsEnvironment, period: StatsPeriod = .month) {
        self.environment = environment
        self.period = period
    }

    /// Reads the statistics of the period, the fitness age and the year recap again. A call during a read returns
    /// right away, and the read in progress redoes everything at the end (a session deleted or imported in the meantime is seen); if the
    /// read fails, the screen keeps its last state and shows an error.
    public func load() async {
        await read(everything: true)
    }

    /// `everything`: also read the fitness age and the year recap again, which do not depend on the period; a period
    /// change only reads the snapshot. A period changed during the read, including during that of the fitness age or
    /// of the recap (#276), reads the snapshot again at the end.
    private func read(everything: Bool) async {
        guard !isLoading else {
            if everything { needsReload = true }
            return
        }
        isLoading = true
        defer { isLoading = false }
        var everything = everything
        var requested: StatsPeriod
        repeat {
            repeat {
                if needsReload { everything = true }
                needsReload = false
                requested = period
                do {
                    snapshot = try await environment.service.snapshot(for: requested)
                    errorMessage = nil
                } catch {
                    errorMessage = String(localized: "Pulse n'a pas pu lire tes statistiques.", bundle: .module)
                    failureCount += 1
                }
            } while requested != period || needsReload
            if everything {
                everything = false
                await loadFitnessAge()
                await loadYearSummary()
            }
        } while requested != period || needsReload
        hasLoaded = true
    }

    /// The year recap announced by the card; `nil` without an announcement.
    func yearReviewModel() -> YearReviewModel? {
        guard let service = environment.yearReview, let summary = yearSummary else { return nil }
        return YearReviewModel(service: service, year: summary.year, calendar: environment.calendar)
    }

    /// A read that fails removes the card, without a message: the rest of the tab does not depend on it.
    private func loadYearSummary() async {
        yearSummary = try? await environment.yearReview?.statsSummary()
    }

    /// « Autoriser la VO2 max » or « Connecter Apple Santé »: the access request to Apple Health (iOS only shows the types
    /// never asked: VO2 max alone, or all of them if Apple Health was never asked), then the read again
    /// of the card. Never called without a gesture from the person.
    public func authorizeFitnessAge() async {
        guard !isAuthorizingFitnessAge else { return }
        isAuthorizingFitnessAge = true
        defer { isAuthorizingFitnessAge = false }
        do {
            try await environment.fitnessAge.authorize()
        } catch {
            fitnessAgeFailed = true
            return
        }
        await loadFitnessAge()
    }

    /// The week recap sheet that contains `weekStart`; `nil` without a recap service.
    public func weekReviewModel(weekStart: Date) -> WeekReviewModel? {
        environment.weekReviews.map { WeekReviewModel(service: $0, weekStart: weekStart, calendar: environment.calendar) }
    }

    /// The sheet of the week recap that is ending (the current week on Sunday, the previous one otherwise).
    public func endingWeekReviewModel() -> WeekReviewModel? {
        weekReviewModel(weekStart: WeekReviewCalendar.endingWeek(now: environment.now(), calendar: environment.calendar))
    }

    /// The list of past recaps; `nil` without a recap service.
    func weekReviewListModel() -> WeekReviewListModel? {
        environment.weekReviews.map { WeekReviewListModel(service: $0, calendar: environment.calendar) }
    }

    /// « Réessayer » on the failed card (#291): reads only the fitness age again.
    public func retryFitnessAge() async {
        await loadFitnessAge()
    }

    /// A read that fails lets the screen show: only the card says so.
    private func loadFitnessAge() async {
        do {
            fitnessAge = try await environment.fitnessAge.reading()
            fitnessAgeFailed = false
        } catch {
            fitnessAgeFailed = true
        }
    }
}
