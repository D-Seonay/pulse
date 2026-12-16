import Foundation
import PulseDomain
import PulseRecoveryEngine
import Synchronization

/// Le réglage « Tenir compte de mon cycle » (#243), gardé par appareil, hors du profil synchronisé : coupé par défaut.
public protocol CyclePreferenceStore: Sendable {
    var considersCycle: Bool { get }
    func setConsidersCycle(_ on: Bool)
}

/// Réglage gardé dans `UserDefaults`, dans la suite que la suppression totale vide. Seul le nom de la suite est retenu :
/// `UserDefaults` n'est pas `Sendable`.
public final class UserDefaultsCyclePreferenceStore: CyclePreferenceStore {
    static let considersCycleKey = "pulse.cycle.considersCycle"

    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public var considersCycle: Bool {
        defaults.bool(forKey: Self.considersCycleKey)
    }

    public func setConsidersCycle(_ on: Bool) {
        defaults.set(on, forKey: Self.considersCycleKey)
    }
}

/// Réglage en mémoire, pour les tests et les aperçus.
public final class InMemoryCyclePreferenceStore: CyclePreferenceStore {
    private let stored: Mutex<Bool>

    public init(considersCycle: Bool = false) {
        stored = Mutex(considersCycle)
    }

    public var considersCycle: Bool { stored.withLock { $0 } }

    public func setConsidersCycle(_ on: Bool) {
        stored.withLock { $0 = on }
    }
}

/// Ce que les Paramètres disent des règles lues, réglage allumé. Jamais la phase : Pulse n'est pas un outil de suivi du cycle.
public enum CycleReading: Sendable, Equatable {
    /// Aucun jour de règles sur les 300 derniers jours : rien de noté dans Apple Santé, ou lecture refusée (HealthKit ne le dit
    /// pas). Le score se calcule comme d'habitude.
    case noData
    /// Apple Santé n'a pas pu être lu.
    case unreadable
    /// Les dernières règles notées commencent ce jour-là ; `estimatesPhase` est faux quand elles sont trop anciennes pour situer
    /// le jour dans le cycle.
    case lastPeriod(start: Date, estimatesPhase: Bool)
}

/// The outcome of a cycle read for the score.
public enum CycleRead: Sendable, Equatable {
    /// « Tenir compte de mon cycle » is off.
    case off
    /// The setting is on but Apple Health could not be read (iPhone locked in the background) and no earlier read is kept.
    case unreadable
    /// The setting is on and the flow days were read; `nil` without an estimated phase.
    case read(CycleContext?)

    /// What the engine receives.
    public var context: CycleContext? {
        if case .read(let context) = self { return context }
        return nil
    }
}

/// Lit les règles notées dans Apple Santé, à la demande, et en tire la phase du jour (`CycleEstimator`) quand le réglage est
/// allumé. Rien n'est écrit : ni cache sur disque, ni champ du profil, rien ne quitte l'iPhone. La dernière lecture réussie est
/// seulement gardée en mémoire, le temps que l'app vit : une passe d'arrière-plan, iPhone verrouillé, ne peut pas lire Apple
/// Santé et garderait sinon le score sans le cycle jusqu'au prochain retour dans l'app.
public struct CycleTracking: Sendable {
    private let store: any CyclePreferenceStore
    private let source: any HealthCycleSource
    private let calendar: Calendar
    private let lastRead = LastFlowRead()

    /// Les jours de règles de la dernière lecture réussie, en mémoire seulement.
    private final class LastFlowRead: Sendable {
        let days = Mutex<[Date]?>(nil)
    }

    public init(store: any CyclePreferenceStore, source: any HealthCycleSource, calendar: Calendar) {
        self.store = store
        self.source = source
        self.calendar = calendar
    }

    public var isEnabled: Bool { store.considersCycle }

    /// Allume le réglage : demande d'abord la lecture du flux menstruel (la feuille d'iOS, la première fois). Une demande qui
    /// échoue (Apple Santé indisponible) laisse le réglage coupé et remonte l'erreur. Une lecture refusée ne se voit pas : les
    /// Paramètres diront alors qu'aucune règle n'est lue.
    public func enable() async throws {
        try await source.requestMenstrualFlowAuthorization()
        store.setConsidersCycle(true)
    }

    public func disable() {
        store.setConsidersCycle(false)
        lastRead.days.withLock { $0 = nil }
    }

    /// Ce que le moteur reçoit pour le jour de `now` ; `nil` réglage coupé, Apple Santé illisible, ou sans phase estimée.
    public func context(at now: Date) async -> CycleContext? {
        await read(at: now).context
    }

    /// The day's cycle read, telling a setting that is off apart from a Health store that could not be read (#291): with the
    /// setting on and nothing read, the noon pass must not freeze a score computed without the cycle.
    public func read(at now: Date) async -> CycleRead {
        guard isEnabled else { return .off }
        switch await estimate(at: now) {
        case .failure: return .unreadable
        case .success(let estimate): return .read(estimate?.context)
        }
    }

    /// Ce que les Paramètres affichent ; `nil` réglage coupé.
    public func reading(at now: Date) async -> CycleReading? {
        guard isEnabled else { return nil }
        switch await estimate(at: now) {
        case .failure: return .unreadable
        case .success(nil): return .noData
        case .success(let estimate?):
            guard let start = estimate.lastPeriodStart else { return .noData }
            return .lastPeriod(start: start, estimatesPhase: estimate.phase != nil)
        }
    }

    private struct ReadFailure: Error {}

    private func estimate(at now: Date) async -> Result<CycleEstimate?, ReadFailure> {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -CycleEstimator.readWindowDays, to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return .success(nil) }
        let days: [Date]
        do {
            days = try await source.menstrualFlowDays(from: start, to: end)
            lastRead.days.withLock { $0 = days }
        } catch {
            guard let remembered = lastRead.days.withLock({ $0 }) else { return .failure(ReadFailure()) }
            days = remembered
        }
        return .success(CycleEstimator.estimate(flowDays: days, on: now, calendar: calendar))
    }
}
