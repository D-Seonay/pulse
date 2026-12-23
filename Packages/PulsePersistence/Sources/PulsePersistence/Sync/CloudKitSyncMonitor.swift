import CoreData
import Foundation
import os
import PulseDomain

/// Follows the store's iCloud syncs (`NSPersistentCloudKitContainer.eventChangedNotification`, which SwiftData also
/// publishes) and keeps, in the preferences, the last successful one and the last error. A notification is handled on the
/// queue that publishes it: the state is protected by a lock.
public final class CloudKitSyncMonitor: CloudSyncMonitoring, @unchecked Sendable {
    static let defaultsKey = "cloudSyncStatus"

    private let defaults: UserDefaults
    private let state: OSAllocatedUnfairLock<CloudSyncStatus>
    private let center: NotificationCenter?
    private var observer: (any NSObjectProtocol)?

    /// Nil `suiteName`: `UserDefaults.standard`. Without `center`, no event is observed (tests).
    public init(suiteName: String?, center: NotificationCenter? = .default) {
        defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        let stored = defaults.data(forKey: Self.defaultsKey).flatMap { data in
            logger.attempt("État de synchro illisible") { try JSONDecoder().decode(CloudSyncStatus.self, from: data) }
        }
        state = OSAllocatedUnfairLock(initialState: stored ?? CloudSyncStatus())
        self.center = center
        observer = center?.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                                       queue: nil) { [weak self] notification in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  let summary = Self.summary(of: event) else { return }
            self?.record(summary)
        }
    }

    deinit {
        if let observer { center?.removeObserver(observer) }
    }

    public func status() async -> CloudSyncStatus? {
        state.withLock { $0 }
    }

    /// Notes a finished sync and saves it.
    func record(_ event: CloudSyncEvent) {
        let status = state.withLock { status in
            status.record(event)
            return status
        }
        if let data = logger.attempt("État de synchro non encodé", { try JSONEncoder().encode(status) }) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    /// A finished event; `nil` while it is running. A successful setup is not a sync: it is ignored.
    static func summary(of event: NSPersistentCloudKitContainer.Event) -> CloudSyncEvent? {
        guard let endDate = event.endDate else { return nil }
        if event.succeeded {
            return event.type == .setup ? nil : CloudSyncEvent(endDate: endDate, problem: nil)
        }
        return CloudSyncEvent(endDate: endDate, problem: CloudSyncErrorClassifier.classify(event.error))
    }
}
