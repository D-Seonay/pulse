import Foundation
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

// MARK: - Photos

extension AppDependencies {
    /// The real app's body photos folder: in Application Support, protected and excluded from backups by the repository.
    static var bodyPhotosDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Pulse/BodyPhotos", directoryHint: .isDirectory)
    }

    /// The app's session and body photos, assembled once at launch.
    struct PhotoDependencies: Sendable {
        /// The session photos, synced: the live session deletes them with an abandoned session.
        let sessionRepository: any SessionPhotoRepository
        /// The only path to the session photos: live session, recaps and session detail screens.
        let sessions: SessionPhotoService
        /// The only path to the body photos, in the foreground only. Its repository is the wiring's, which the full deletion
        /// also clears: two repositories on one folder would lose index updates.
        let body: BodyPhotoService
        /// « Verrouiller avec Face ID », in the preferences suite that the full deletion clears.
        let bodyLock: any BodyPhotoLockStore
        let ownerAuthentication: any DeviceOwnerAuthenticating
        /// The reminder to retake body photos: its setting in the preferences suite that the full deletion clears,
        /// and its neutral local notifications.
        let reminders: BodyPhotoReminders

        init(_ wiring: Wiring, container: ModelContainer, measurements: any BodyMeasurementRepository) {
            let timeZone = wiring.calendar.timeZone
            sessionRepository = SwiftDataSessionPhotoRepository(modelContainer: container)
            sessions = SessionPhotoService(repository: sessionRepository, timeZone: timeZone, now: wiring.now)
            body = BodyPhotoService(store: wiring.bodyPhotos, measurements: measurements, calendar: wiring.calendar,
                                    timeZone: timeZone, now: wiring.now)
            bodyLock = UserDefaultsBodyPhotoLockStore(suiteName: wiring.defaultsSuite)
            reminders = BodyPhotoReminders(store: UserDefaultsBodyPhotoReminderStore(suiteName: wiring.defaultsSuite),
                                           scheduler: wiring.bodyPhotoReminders, notifications: wiring.notifications,
                                           notificationStatus: wiring.notificationStatus, calendar: wiring.calendar)
            ownerAuthentication = Self.ownerAuthentication(for: wiring.launch)
        }

        /// Face ID or the iPhone passcode. In the UI test modes (`-PulseStore inMemory|disk`, Debug only), a
        /// fake that never presents the system prompt. In Release, the launch options are not read and the
        /// fake is not compiled: the real Face ID, always.
        static func ownerAuthentication(for launch: LaunchOptions) -> any DeviceOwnerAuthenticating {
            #if DEBUG
            if launch.storeInMemory || launch.storeOnDisk {
                return UITestOwnerAuthenticator(scenario: launch.ownerAuthentication)
            }
            #endif
            return LocalAuthenticationOwnerAuthenticator()
        }
    }
}
