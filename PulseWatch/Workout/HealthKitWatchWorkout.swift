import Foundation
import HealthKit
import PulseWatchLink

/// La séance HealthKit de la montre (spec V2c §5.5) : une `HKWorkoutSession` de musculation en intérieur et son builder en direct,
/// qui collecte la FC et l'énergie active. Elle affiche la FC, garde l'app vivante poignet baissé et écrit l'entraînement à la
/// fin, avec l'identifiant de la séance. Le modèle décide quand commencer, écrire ou jeter : cet adaptateur ne fait qu'exécuter.
/// `HKHealthStore`, la séance et les builders sont thread-safe ; l'état mutable est gardé par un verrou, d'où `@unchecked Sendable`.
final class HealthKitWatchWorkout: NSObject, WatchWorkoutRunning, @unchecked Sendable {
    /// `finish` sans séance en cours.
    struct NotRunning: Error {}
    /// `finishWorkout()` sans entraînement ni erreur : HealthKit l'écrira peut-être plus tard, il n'est pas jeté.
    struct WorkoutNotReturned: Error {}

    /// Écriture des entraînements et de l'énergie active, lecture de la FC et de l'énergie (§4.1).
    static let sharedTypes: Set<HKSampleType> = [HKWorkoutType.workoutType(), HKQuantityType(.activeEnergyBurned)]
    static let readTypes: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
    private static let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

    let store: HKHealthStore
    private let lock = NSLock()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    /// Début de la collecte : la date de `begin`, ou celle de la séance reprise.
    private var beganAt: Date?
    private var heartRates: AsyncStream<Double>.Continuation?
    /// La reprise en cours après un plantage : le délégué et le modèle la partagent, pour un seul appel à HealthKit.
    private var recovery: Task<Bool, Never>?

    init(store: HKHealthStore = HKHealthStore()) {
        self.store = store
    }

    // MARK: - Autorisation

    /// HealthKit cache le statut de lecture : un refus de la FC ne se voit pas, la FC n'arrive simplement pas. Le statut de la
    /// demande dit seulement s'il reste un type jamais demandé (lecture comprise) ; l'écriture des entraînements décide du reste.
    func authorization() async -> WatchHealthAuthorization {
        guard HKHealthStore.isHealthDataAvailable() else { return .denied }
        do {
            let request = try await store.statusForAuthorizationRequest(toShare: Self.sharedTypes, read: Self.readTypes)
            if request == .shouldRequest { return .notDetermined }
        } catch {
            logger.failure("Statut de la demande Santé illisible", error)
        }
        switch store.authorizationStatus(for: HKWorkoutType.workoutType()) {
        case .sharingAuthorized: return .authorized
        case .notDetermined: return .notDetermined
        case .sharingDenied: return .denied
        @unknown default: return .denied
        }
    }

    /// Une demande refusée ou interrompue n'empêche rien : l'état relu dit ce qui est permis.
    func requestAuthorization() async -> WatchHealthAuthorization {
        guard HKHealthStore.isHealthDataAvailable() else { return .denied }
        do {
            try await store.requestAuthorization(toShare: Self.sharedTypes, read: Self.readTypes)
        } catch {
            logger.failure("Demande d'autorisation Santé en échec", error)
        }
        return await authorization()
    }

    // MARK: - Séance

    var status: WatchWorkoutStatus {
        get async {
            lock.withLock {
                guard let session, Self.isAlive(session), let beganAt else { return .none }
                return .running(beganAt: beganAt)
            }
        }
    }

    /// Jamais deux séances : une séance encore ouverte est jetée d'abord.
    func begin(at date: Date) async throws {
        await discard()
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
        let builder = session.associatedWorkoutBuilder()
        attach(session, builder: builder)
        lock.withLock {
            self.session = session
            self.builder = builder
            beganAt = date
        }
        session.startActivity(with: date)
        do {
            try await builder.beginCollection(at: date)
        } catch {
            await discard()
            throw error
        }
    }

    /// Un seul flux à la fois : un nouvel appel termine le précédent. Il se termine avec la séance.
    func heartRates() async -> AsyncStream<Double> {
        let (stream, continuation) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        let previous = lock.withLock {
            defer { heartRates = continuation }
            return heartRates
        }
        previous?.finish()
        return stream
    }

    /// Termine la collecte à l'heure de fin retenue, ajoute l'identifiant de la séance et écrit l'entraînement ; rend son
    /// identifiant et la FC moyenne et maximale du builder. Un échec jette l'entraînement : la séance ne tourne jamais seule.
    func finish(sessionID: UUID, endedAt: Date) async throws -> WatchWorkoutSummary {
        guard let (session, builder) = takeLiveSession() else { throw NotRunning() }
        let finished: HKWorkout?
        do {
            session.end()
            try await builder.endCollection(at: endedAt)
            try await builder.addMetadata([HKMetadataKeyExternalUUID: sessionID.uuidString])
            finished = try await builder.finishWorkout()
        } catch {
            builder.discardWorkout()
            throw error
        }
        // Sans entraînement ni erreur, rien n'est jeté : le modèle répond « jeté » et l'iPhone écrit (doublon possible, §5.6).
        guard let workout = finished else { throw WorkoutNotReturned() }
        let heartRate = builder.statistics(for: HKQuantityType(.heartRate))
        return (workout.uuid, heartRate?.averageQuantity()?.doubleValue(for: Self.beatsPerMinute),
                heartRate?.maximumQuantity()?.doubleValue(for: Self.beatsPerMinute))
    }

    /// Une reprise en cours est attendue d'abord : la séance qu'elle rattache est jetée avec le reste.
    func discard() async {
        if let pending = lock.withLock({ recovery }) { _ = await pending.value }
        guard let (session, builder) = takeLiveSession() else { return }
        session.end()
        builder.discardWorkout()
    }

    // MARK: - Reprise après un plantage

    /// Rattache la séance que HealthKit garde encore après un plantage (`handleActiveWorkoutRecovery()`) : le builder est
    /// restauré par le système, la source de données et les délégués sont à recréer. Les appels simultanés (délégué, ouverture
    /// par le modèle) partagent la même reprise ; une séance déjà rattachée répond tout de suite.
    func recover() async -> Bool {
        let task = lock.withLock {
            if let recovery { return recovery }
            let task = Task { await self.performRecovery() }
            recovery = task
            return task
        }
        let isRunning = await task.value
        lock.withLock { if recovery == task { recovery = nil } }
        return isRunning
    }

    private func performRecovery() async -> Bool {
        if let live = lock.withLock({ session }) { return Self.isAlive(live) }
        let recovered: HKWorkoutSession?
        do {
            recovered = try await store.recoverActiveWorkoutSession()
        } catch {
            logger.failure("Reprise de la séance de musculation impossible", error)
            return false
        }
        guard let recovered, Self.isAlive(recovered) else { return false }
        let builder = recovered.associatedWorkoutBuilder()
        attach(recovered, builder: builder)
        let isAttached = lock.withLock {
            // Une séance commencée pendant l'attente garde la sienne.
            guard session == nil else { return false }
            session = recovered
            self.builder = builder
            // Début inconnu : jamais adoptée par une séance (le modèle compare ce début à celui de la séance).
            beganAt = builder.startDate ?? recovered.startDate ?? .distantPast
            return true
        }
        if !isAttached {
            recovered.end()
            builder.discardWorkout()
        }
        return isAttached
    }

    // MARK: - Suppression

    /// Supprime un entraînement écrit par la montre et l'énergie qu'elle y a jointe ; `HKSource.default()` est ici la source de
    /// l'app montre (spec §12, vérification a). La FC reste : HealthKit ne dit pas qui la possède, aucun code ne la supprime
    /// (vérification c). Faux quand HealthKit refuse (montre verrouillée, base inaccessible) : le modèle garde la demande et la
    /// retente. Sans accès en écriture, il n'y a rien à faire : la montre n'a pas pu écrire, ou l'accès lui a été retiré, et la
    /// demande n'est pas gardée.
    func deleteWorkout(id: UUID) async -> Bool {
        guard store.authorizationStatus(for: HKWorkoutType.workoutType()) == .sharingAuthorized else { return true }
        let ownWorkout = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObject(with: id), HKQuery.predicateForObjects(from: HKSource.default())
        ])
        let energy = HKQuantityType(.activeEnergyBurned)
        do {
            if store.authorizationStatus(for: energy) == .sharingAuthorized {
                let descriptor = HKSampleQueryDescriptor(predicates: [.workout(ownWorkout)], sortDescriptors: [])
                for workout in try await descriptor.result(for: store) {
                    let fromWatch = NSCompoundPredicate(andPredicateWithSubpredicates: [
                        HKQuery.predicateForObjects(from: workout), HKQuery.predicateForObjects(from: HKSource.default())
                    ])
                    try await deleteObjects(of: energy, matching: fromWatch)
                }
            }
            try await deleteObjects(of: HKWorkoutType.workoutType(), matching: ownWorkout)
            return true
        } catch {
            logger.failure("Entraînement de la montre non supprimé, retenté plus tard", error)
            return false
        }
    }

    private func deleteObjects(of type: HKObjectType, matching predicate: NSPredicate) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            store.deleteObjects(of: type, predicate: predicate) { _, _, error in
                // Rien à supprimer n'est pas un échec.
                if let error, (error as? HKError)?.code != .errorNoData {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    // MARK: - Interne

    private func attach(_ session: HKWorkoutSession, builder: HKLiveWorkoutBuilder) {
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        session.delegate = self
        builder.delegate = self
    }

    private func takeLiveSession() -> (HKWorkoutSession, HKLiveWorkoutBuilder)? {
        lock.withLock {
            guard let session, let builder else { return nil }
            self.session = nil
            self.builder = nil
            beganAt = nil
            heartRates?.finish()
            heartRates = nil
            return (session, builder)
        }
    }

    /// Ni terminée ni arrêtée : une séance qui vient de commencer peut encore être en préparation.
    private static func isAlive(_ session: HKWorkoutSession) -> Bool {
        session.state != .ended && session.state != .stopped
    }
}

// MARK: - Délégués

extension HealthKitWatchWorkout: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    /// La séance terminée hors de Pulse (par le système) : le flux de FC se termine, `status` repasse à `none`.
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        endHeartRates(of: workoutSession)
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        logger.failure("Séance de musculation en échec", error)
        endHeartRates(of: workoutSession)
    }

    /// Le flux de FC de la séance en cours, si `workoutSession` est bien la sienne ; une séance passée est ignorée.
    private func endHeartRates(of workoutSession: HKWorkoutSession) {
        let continuation = lock.withLock { () -> AsyncStream<Double>.Continuation? in
            guard session === workoutSession else { return nil }
            defer { heartRates = nil }
            return heartRates
        }
        continuation?.finish()
    }

    /// La dernière FC collectée, en battements par minute, livrée au flux de la séance en cours.
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let quantity = workoutBuilder.statistics(for: heartRate)?.mostRecentQuantity() else { return }
        let bpm = quantity.doubleValue(for: Self.beatsPerMinute)
        let continuation = lock.withLock { builder === workoutBuilder ? heartRates : nil }
        continuation?.yield(bpm)
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
