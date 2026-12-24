import Foundation
import HealthKit

/// Wakes the app when Apple Health receives a new night, HRV or resting heart rate, even with the app closed.
/// `HKHealthStore` is thread-safe; the own state (running queries, wake action) is protected by a lock, hence
/// `@unchecked Sendable`.
public final class HealthKitBackgroundDelivery: @unchecked Sendable {
    private let store: HKHealthStore
    private let lock = NSLock()
    private var queries: [HKObserverQuery] = []
    private var onChange: (@Sendable () async -> Void)?
    /// A query received an error (access not granted yet): HealthKit stopped it.
    private var hasFailed = false

    public init(reader: HealthKitReader) {
        store = reader.store
    }

    /// Starts one observer query per observed type and enables immediate background delivery.
    /// On each wake, `onChange` is awaited, then HealthKit is told that the delivery was handled.
    public func start(onChange: @escaping @Sendable () async -> Void) {
        lock.withLock {
            self.onChange = onChange
            register()
        }
    }

    /// To call again once Apple Health access is granted: on a fresh install, the queries started at launch, before the
    /// authorization, failed and HealthKit stopped them. No effect if `start` was not called.
    public func restart() {
        lock.withLock { register() }
    }

    /// On return to the foreground: restarts the queries if HealthKit stopped one, for example because Apple Health access
    /// was granted later in Settings (spec M4 §20). No effect otherwise: each restart triggers a read.
    public func restartIfStopped() {
        lock.withLock {
            guard hasFailed else { return }
            register()
        }
    }

    /// Replaces the running queries. Called under the lock.
    private func register() {
        guard let onChange else { return }
        hasFailed = false
        queries.forEach(store.stop)
        queries = HealthKitTypes.observed.map { type in
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, error in
                let done = CompletionBox(completion)
                // An error (authorization not given yet, protected data) carries nothing new to read.
                guard error == nil else {
                    self?.markFailed()
                    done.call()
                    return
                }
                Task {
                    await onChange()
                    done.call()
                }
            }
            store.execute(query)
            // Without the authorization or the background right, enabling fails: foreground reads remain, and the failure is
            // logged (#216), otherwise nothing would say why the morning score no longer arrives with the app closed.
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { enabled, error in
                if let error {
                    logger.failure("Livraison Apple Santé en arrière-plan non activée", error)
                } else if !enabled {
                    logger.notice("Livraison Apple Santé en arrière-plan refusée")
                }
            }
            return query
        }
    }
}

extension HealthKitBackgroundDelivery {
    fileprivate func markFailed() {
        lock.withLock { hasFailed = true }
    }
}

/// The HealthKit completion handler is not `Sendable`; it is called only once, after `onChange`.
private final class CompletionBox: @unchecked Sendable {
    private let completion: HKObserverQueryCompletionHandler

    init(_ completion: @escaping HKObserverQueryCompletionHandler) {
        self.completion = completion
    }

    func call() {
        completion()
    }
}
