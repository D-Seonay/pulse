import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Ce que le rafraîchissement du jour a lu et décidé, pour l'écran d'accueil.
public struct DayRefresh: Sendable, Equatable {
    public var profile: UserProfile?
    public var nights: [NightSample]
    /// L'instant de la lecture Apple Santé qui a produit `nights` ; nul si elle a échoué (les nuits viennent alors du cache).
    public var readAt: Date?
    public var plannedDay: PlannedDay
    /// Nul si le calcul du score a échoué.
    public var score: TodayScore?
    public var session: TodaySession
    /// Le check-in du jour : celui du score estimé, ou le ressenti ajouté au score mesuré.
    public var checkIn: CheckIn?
    /// Le programme actif relu ; `nil` sans programme actif ou s'il n'a pas pu être lu.
    public var program: Program?

    /// La phase du cycle du jour, quand « Tenir compte de mon cycle » est allumé et qu'elle s'estime (#243).
    public var cycle: CycleContext?
    /// Les nuits lutéales plus anciennes que `nights` auxquelles le score s'est comparé (#278) ; l'écran « Pourquoi » les relit
    /// pour dire la même chose que le score.
    public var cycleNights: [NightSample]

    /// Toutes les nuits que le score a lues, chronologiques : `cycleNights` puis `nights`.
    public var allNights: [NightSample] { cycleNights + nights }

    public init(profile: UserProfile?, nights: [NightSample], readAt: Date?, plannedDay: PlannedDay, score: TodayScore?,
                session: TodaySession, checkIn: CheckIn?, program: Program? = nil,
                cycle: CycleContext? = nil, cycleNights: [NightSample] = []) {
        self.profile = profile
        self.nights = nights
        self.readAt = readAt
        self.plannedDay = plannedDay
        self.score = score
        self.session = session
        self.checkIn = checkIn
        self.program = program
        self.cycle = cycle
        self.cycleNights = cycleNights
    }

    /// Un rafraîchissement qui n'a rien lu : ni nuits, ni programme, ni score.
    static func empty(profile: UserProfile?) -> DayRefresh {
        DayRefresh(profile: profile, nights: [], readAt: nil, plannedDay: .noProgram, score: nil,
                   session: TodaySession(plannedDay: .noProgram, recovery: nil), checkIn: nil)
    }
}
