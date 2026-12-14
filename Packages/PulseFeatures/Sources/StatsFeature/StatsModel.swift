import Foundation
import Observation
import PulseServices

/// L'état de l'onglet Stats (spec M7 §5) : la vue choisie, la période et les six vues calculées pour cette période.
@MainActor
@Observable
public final class StatsModel {
    public private(set) var snapshot: StatsSnapshot?
    public private(set) var errorMessage: String?
    /// Le nombre de lectures échouées : chaque échec, même au texte identique, s'annonce à VoiceOver.
    public private(set) var failureCount = 0
    public private(set) var hasLoaded = false
    /// L'âge de forme, relu avec le reste de l'onglet ; `nil` avant la première lecture. Il ne dépend pas de la période.
    public private(set) var fitnessAge: FitnessAgeReading?
    /// Vrai quand la dernière lecture de l'âge de forme (ou la demande d'accès) a échoué : la carte garde son dernier état.
    public private(set) var fitnessAgeFailed = false
    /// Vrai pendant la demande d'accès à la VO2 max : le bouton ne se retouche pas.
    public private(set) var isAuthorizingFitnessAge = false
    /// L'annonce du bilan de l'année, en décembre et en janvier au-delà de 5 séances ; `nil` : pas de carte « Ton année ».
    public private(set) var yearSummary: YearReviewSummary?
    public var view: StatsView = .load
    /// Changer la période relit les statistiques.
    public var period: StatsPeriod {
        didSet {
            guard period != oldValue else { return }
            reloadTask = Task { await read(everything: !hasLoaded) }
        }
    }

    @ObservationIgnored let environment: StatsEnvironment
    @ObservationIgnored private var isLoading = false
    /// Une relecture demandée pendant une lecture (données changées) : la lecture en cours refait tout à la fin. Un changement
    /// de période pendant une lecture se lit à la période elle-même.
    @ObservationIgnored private var needsReload = false
    /// La relecture lancée par le dernier changement de période ; les tests l'attendent.
    @ObservationIgnored var reloadTask: Task<Void, Never>?

    public init(environment: StatsEnvironment, period: StatsPeriod = .month) {
        self.environment = environment
        self.period = period
    }

    /// Relit les statistiques de la période, l'âge de forme et le bilan de l'année. Un appel pendant une lecture rend la main
    /// tout de suite, et la lecture en cours refait tout à la fin (une séance supprimée ou importée entre-temps est vue) ; si la
    /// lecture échoue, l'écran garde son dernier état et affiche une erreur.
    public func load() async {
        await read(everything: true)
    }

    /// `everything` : relire aussi l'âge de forme et le bilan de l'année, qui ne dépendent pas de la période ; un changement de
    /// période ne relit que l'instantané. Une période changée pendant la lecture, y compris pendant celle de l'âge de forme ou
    /// du bilan (#276), relit l'instantané à la fin.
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

    /// Le bilan de l'année annoncé par la carte ; `nil` sans annonce.
    func yearReviewModel() -> YearReviewModel? {
        guard let service = environment.yearReview, let summary = yearSummary else { return nil }
        return YearReviewModel(service: service, year: summary.year, calendar: environment.calendar)
    }

    /// Une lecture qui échoue retire la carte, sans message : le reste de l'onglet n'en dépend pas.
    private func loadYearSummary() async {
        yearSummary = try? await environment.yearReview?.statsSummary()
    }

    /// « Autoriser la VO2 max » ou « Connecter Apple Santé » : la demande d'accès à Apple Santé (iOS ne montre que les types
    /// jamais demandés : la seule VO2 max, ou tous si Apple Santé n'a jamais été demandé), puis la relecture
    /// de la carte. Jamais appelé sans un geste de la personne.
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

    /// La feuille du bilan de la semaine qui contient `weekStart` ; `nil` sans service des bilans.
    public func weekReviewModel(weekStart: Date) -> WeekReviewModel? {
        environment.weekReviews.map { WeekReviewModel(service: $0, weekStart: weekStart, calendar: environment.calendar) }
    }

    /// La feuille du bilan de la semaine qui se termine (la semaine en cours le dimanche, la précédente sinon).
    public func endingWeekReviewModel() -> WeekReviewModel? {
        weekReviewModel(weekStart: WeekReviewCalendar.endingWeek(now: environment.now(), calendar: environment.calendar))
    }

    /// La liste des bilans passés ; `nil` sans service des bilans.
    func weekReviewListModel() -> WeekReviewListModel? {
        environment.weekReviews.map { WeekReviewListModel(service: $0, calendar: environment.calendar) }
    }

    /// « Réessayer » sur la carte en échec (#291) : relit l'âge de forme seul.
    public func retryFitnessAge() async {
        await loadFitnessAge()
    }

    /// Une lecture qui échoue laisse l'écran s'afficher : seule la carte le dit.
    private func loadFitnessAge() async {
        do {
            fitnessAge = try await environment.fitnessAge.reading()
            fitnessAgeFailed = false
        } catch {
            fitnessAgeFailed = true
        }
    }
}
