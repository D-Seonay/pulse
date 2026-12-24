import Foundation
import PulseDomain
import SwiftData

/// Total erasure (spec M2 §7.2): store, body photos and their export, widget snapshot, preferences, exports and shareable GPX
/// file, then Apple Health on request, then notifications.
public struct SwiftDataEraser: DataEraser {
    private let container: ModelContainer
    private let defaultsSuite: String?
    private let defaultsDomain: String
    private let healthEraser: any HealthErasing
    private let notifications: (any NotificationCanceling)?
    private let widgets: (any WidgetPublishing)?
    private let exportsDirectory: URL
    private let bodyPhotos: (any BodyPhotoStore)?
    private let bodyPhotoExportDirectory: URL?
    private let runGPXDirectory: URL?

    /// `defaultsSuite` nil: `UserDefaults.standard`; `defaultsDomain`: the domain to clear (bundle identifier, or the suite).
    /// `widgets`: the widget and Lock Screen snapshot, erased with the store.
    /// `bodyPhotos`: the file repository of the body photos, outside the store, emptied right after it.
    /// `bodyPhotoExportDirectory`: the folder of the body photo export archive, deleted with them.
    /// `runGPXDirectory`: the folder of the GPX file of a run to share (a track, so positions), deleted with the
    /// exports.
    public init(container: ModelContainer, defaultsSuite: String?, defaultsDomain: String, healthEraser: any HealthErasing,
                notifications: (any NotificationCanceling)?, widgets: (any WidgetPublishing)?, exportsDirectory: URL,
                bodyPhotos: (any BodyPhotoStore)? = nil, bodyPhotoExportDirectory: URL? = nil, runGPXDirectory: URL? = nil) {
        self.container = container
        self.defaultsSuite = defaultsSuite
        self.defaultsDomain = defaultsDomain
        self.healthEraser = healthEraser
        self.notifications = notifications
        self.widgets = widgets
        self.exportsDirectory = exportsDirectory
        self.bodyPhotos = bodyPhotos
        self.bodyPhotoExportDirectory = bodyPhotoExportDirectory
        self.runGPXDirectory = runGPXDirectory
    }

    /// An error from erasing the body photos or Apple Health is rethrown after everything else has been done.
    public func eraseEverything(options: EraseOptions) async throws {
        try await StoreWiper(modelContainer: container).wipeAll()
        var bodyPhotosError: (any Error)?
        do {
            try await bodyPhotos?.deleteAll()
        } catch {
            bodyPhotosError = error
        }
        do {
            if let bodyPhotoExportDirectory, FileManager.default.fileExists(atPath: bodyPhotoExportDirectory.path) {
                try FileManager.default.removeItem(at: bodyPhotoExportDirectory)
            }
        } catch {
            bodyPhotosError = bodyPhotosError ?? error
        }
        await widgets?.clear()
        let defaults = defaultsSuite.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        defaults.removePersistentDomain(forName: defaultsDomain)
        for directory in [exportsDirectory, runGPXDirectory].compactMap({ $0 })
        where FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
        var healthError: (any Error)?
        if options.includeAppleHealth {
            do {
                try await healthEraser.deleteAllSamplesWrittenByPulse()
            } catch {
                healthError = error
            }
        }
        await notifications?.cancelAllScheduled()
        if let bodyPhotosError { throw bodyPhotosError }
        if let healthError { throw healthError }
    }
}
