import Foundation
import Observation
import PulseDomain
import PulseServices
import SwiftUI

/// The state of the Body photos section: the lock (Face ID or passcode), the cover when the app is no longer active, the
/// list by day, adding, deleting, export and the lock setting. No file is read while the section is locked: the list and
/// thumbnails only load once unlocked, and are forgotten as soon as it locks again.
@MainActor @Observable
public final class BodyPhotosModel {
    public private(set) var lockState: BodyPhotosLockState = .locked
    /// True as soon as the scene is no longer active (app switcher, control center, call): the cover hides the section.
    public private(set) var isCovered = false
    public private(set) var days: [BodyPhotoDay] = []
    public private(set) var thumbnails: [UUID: Data] = [:] {
        // A forgotten thumbnail (relock, deletion) takes its decoded image with it: nothing stays in memory without it.
        didSet { decoded.keep(Set(thumbnails.keys)) }
    }
    /// The decoded thumbnails, for the list boxes; never more than the thumbnails held.
    @ObservationIgnored let decoded = DecodedPhotoCache()
    /// True until the appearance says otherwise: without a passcode, neither lock nor encryption. Without an authenticator, it
    /// stays true: the section stays locked rather than opening.
    public private(set) var hasPasscode = true
    /// True during an authentication request: the switch and « Déverrouiller » wait.
    public private(set) var isAuthenticating = false
    public private(set) var isExporting = false
    public private(set) var errorMessage: String?
    /// The last VoiceOver announcement; the view posts it.
    public private(set) var announcement: String?
    /// Changes with each announcement: two « Photo ajoutée » in a row are said twice.
    public private(set) var announcementSerial = 0
    /// The « Verrouiller avec Face ID » setting, copied from the store so the view follows it.
    private var lockSetting: Bool
    /// The photo reminder rhythm, copied from the setting so the view follows it; disabled without reminders wired in.
    public internal(set) var reminderInterval: BodyPhotoReminderInterval
    /// True when Pulse notifications are off in the iOS settings: the reminder would not appear.
    public internal(set) var notificationsDenied = false

    @ObservationIgnored private let service: BodyPhotoService
    @ObservationIgnored private let authentication: (any DeviceOwnerAuthenticating)?
    @ObservationIgnored private let lock: any BodyPhotoLockStore
    /// The reminder to take photos again; `nil`: no reminder setting.
    @ObservationIgnored let reminders: BodyPhotoReminders?
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var phase: ScenePhase = .active
    /// True between `appear` and `disappear`: an authentication that succeeds after leaving the section unlocks nothing.
    @ObservationIgnored private var isInSection = false
    /// True when the background just relocked: the return to the foreground asks for Face ID again, once.
    @ObservationIgnored private var promptsOnActive = false
    /// The export archive not yet saved or discarded.
    @ObservationIgnored private var pendingExport: URL?
    /// The Face ID request launched on return to the foreground (tests await it).
    @ObservationIgnored private(set) var pendingUnlock: Task<Void, Never>?
    /// The section screens on screen (list, comparison, viewer).
    @ObservationIgnored private var visibleScreens = 0
    /// The relock waiting for no section screen to come back (tests await it).
    @ObservationIgnored private(set) var pendingLeave: Task<Void, Never>?

    public init(service: BodyPhotoService, authentication: (any DeviceOwnerAuthenticating)?, lock: any BodyPhotoLockStore,
                reminders: BodyPhotoReminders? = nil, calendar: Calendar, now: @escaping @Sendable () -> Date) {
        self.service = service
        self.authentication = authentication
        self.lock = lock
        self.reminders = reminders
        self.calendar = calendar
        self.now = now
        lockSetting = lock.isLockEnabled
        reminderInterval = reminders?.interval ?? .off
    }

    /// The lock is active: there is a passcode and the setting is not off.
    public var isLockEnabled: Bool { hasPasscode && lockSetting }

    /// True when the cover must hide the section: inactive scene, or locked section.
    public var showsCover: Bool { isCovered || lockState == .locked }

    /// Files are only read when unlocked, or without a passcode (nothing to unlock).
    var canReadFiles: Bool { lockState != .locked }

    /// Now: the bound of a photo's date.
    public var today: Date { now() }

    /// The photos of the list, from the most recent day to the oldest, in the order front, side, back.
    public var photos: [BodyPhoto] {
        days.flatMap { day in BodyPose.allCases.compactMap { day.photos[$0] } }
    }

    /// True when a pose has at least two dates.
    public var canCompare: Bool {
        !BodyPhotoTimeline.comparablePoses(photos, calendar: calendar).isEmpty
    }

    /// The last shot first when there are photos, then the fixed notice and the « no passcode » line if needed.
    public var headerLines: [String] {
        var lines: [String] = []
        if let last = days.first?.day { lines.append(PhotoText.lastShot(last, now: now(), calendar: calendar)) }
        lines.append(PhotoText.bodyNotice)
        if !hasPasscode { lines.append(PhotoText.noPasscodeNotice) }
        return lines
    }

    // MARK: Lock

    /// When the section appears: rereads whether a passcode exists, authenticates if the lock is active, then loads. Coming back
    /// to the already unlocked screen (return from the comparison) reloads without asking again.
    /// Without an authenticator (a forgotten wiring), the section stays locked and never unlocks.
    public func appear() async {
        isInSection = true
        guard let authentication else {
            hasPasscode = true
            if lockState != .locked { relock() }
            return
        }
        hasPasscode = await authentication.isAvailable()
        if !hasPasscode {
            lockState = .unavailable
        } else if !lockSetting {
            lockState = .unlocked
        } else if lockState == .unavailable {
            // A passcode was just created: what was read without a lock is forgotten.
            relock()
        }
        if lockState == .locked {
            await unlock()
        } else {
            await load()
        }
    }

    /// Asks for Face ID (or the passcode). On failure or cancellation, the section stays locked and offers « Déverrouiller ».
    public func unlock() async {
        guard lockState == .locked, isInSection, !isAuthenticating else { return }
        guard await authenticate() else { return }
        guard lockState == .locked, isInSection else { return }
        lockState = .unlocked
        announce(PhotoText.unlocked)
        await load()
    }

    /// `.inactive` covers; `.background` covers and relocks; `.active` uncovers and, after a relock, asks for Face ID again.
    /// Several section screens may relay the same phase: a second call changes nothing.
    public func scenePhaseChanged(_ newPhase: ScenePhase) {
        phase = newPhase
        switch newPhase {
        case .active:
            isCovered = false
            if promptsOnActive {
                promptsOnActive = false
                pendingUnlock = Task { await self.unlock() }
            }
        case .background:
            isCovered = true
            if lockState == .unlocked && isLockEnabled {
                relock()
                promptsOnActive = true
            }
        default:
            isCovered = true
        }
    }

    /// When leaving the section: relocks if the lock is active and forgets the list.
    public func disappear() {
        isInSection = false
        promptsOnActive = false
        pendingUnlock?.cancel()
        if lockState == .unlocked && isLockEnabled {
            relock()
        } else {
            forget()
        }
    }

    /// A section screen appears: a pending relock is canceled.
    public func screenAppeared() {
        visibleScreens += 1
        pendingLeave?.cancel()
        pendingLeave = nil
    }

    /// A section screen disappears. Going from the list to the comparison makes one disappear then the other appear; if no
    /// section screen comes back before `grace` (the section was left or the tab changed), it relocks.
    public func screenDisappeared(grace: Duration = .milliseconds(500)) {
        visibleScreens = max(0, visibleScreens - 1)
        guard visibleScreens == 0 else { return }
        pendingLeave?.cancel()
        pendingLeave = Task { [weak self] in
            try? await Task.sleep(for: grace)
            guard let self, !Task.isCancelled, visibleScreens == 0 else { return }
            disappear()
        }
    }

    private func relock() {
        lockState = .locked
        forget()
    }

    /// Forgets what was read and discards an export archive left pending.
    private func forget() {
        days = []
        thumbnails = [:]
        if pendingExport != nil {
            pendingExport = nil
            Task { [service] in await service.discardExport() }
        }
    }

    /// One authentication; never two at once. It fails if the app went to the background during the request.
    private func authenticate() async -> Bool {
        guard let authentication, !isAuthenticating else { return false }
        isAuthenticating = true
        let succeeded = await authentication.authenticate(reason: PhotoText.unlockReason)
        isAuthenticating = false
        return succeeded && phase != .background
    }

    // MARK: List

    /// Reads the days, then the missing thumbnails. Each read rechecks the lock: a relock along the way leaves nothing in
    /// memory.
    func load() async {
        guard canReadFiles else { return }
        do {
            let loaded = try await service.days()
            guard canReadFiles else { return }
            days = loaded
            errorMessage = nil
            let ids = Set(photos.map(\.id))
            thumbnails = thumbnails.filter { ids.contains($0.key) }
            for photo in photos where thumbnails[photo.id] == nil {
                let data = try? await service.thumbnail(of: photo.id)
                guard canReadFiles else { return }
                if let data { thumbnails[photo.id] = data }
            }
        } catch {
            if canReadFiles { errorMessage = PhotoText.loadFailed }
        }
    }

    /// The full image (JPEG); `nil` while the section is locked, or if it cannot be read (`errorMessage` says so).
    public func image(of photoID: UUID) async -> Data? {
        guard canReadFiles else { return nil }
        do {
            let data = try await service.image(of: photoID)
            return canReadFiles ? data : nil
        } catch {
            if canReadFiles { errorMessage = PhotoText.imageUnavailable }
            return nil
        }
    }

    /// « Photo de face, 1er août 2026 ».
    public func spokenLabel(of photo: BodyPhoto) -> String {
        PhotoText.bodyPhotoLabel(pose: photo.pose, day: photo.takenAt, calendar: calendar)
    }

    /// « 28 octobre », with the year if it is not the current year.
    public func dayTitle(_ day: BodyPhotoDay) -> String {
        PhotoText.dayTitle(day.day, now: now(), calendar: calendar)
    }

    public func agoText(_ day: BodyPhotoDay) -> String {
        PhotoText.ago(day.day, now: now(), calendar: calendar)
    }

    /// « Remplacer la photo de face du 28 octobre ? ».
    public func replaceTitle(_ photo: BodyPhoto) -> String {
        PhotoText.replaceTitle(pose: photo.pose, day: photo.takenAt, calendar: calendar)
    }

    public func makeCompareModel() -> BodyPhotoCompareModel {
        BodyPhotoCompareModel(service: service, photos: photos, calendar: calendar)
    }

    public func clearError() {
        errorMessage = nil
    }
}

// MARK: - Add, delete and settings

extension BodyPhotosModel {
    /// Processes the received image (camera or Photos). The proposed date is the metadata's, otherwise now (a photo just taken
    /// has none), never in the future; it stays editable. `nil` if the image cannot be read (`errorMessage` says so).
    public func prepare(_ data: Data?) async -> BodyPhotoDraft? {
        guard canReadFiles else { return nil }
        errorMessage = nil
        do {
            let processed = try await service.process(data ?? Data())
            let proposed = processed.capturedAt ?? now()
            return BodyPhotoDraft(processed: processed, takenAt: min(proposed, now()))
        } catch {
            errorMessage = PhotoText.unreadableImage
            return nil
        }
    }

    /// The photo of this pose already taken that day: saving will replace it, after confirmation.
    public func photoToReplace(pose: BodyPose, on date: Date) async -> BodyPhoto? {
        guard canReadFiles else { return nil }
        return try? await service.existing(pose: pose, on: date)
    }

    /// Saves the photo; `replacing` is the photo whose replacement the user confirmed (`photoToReplace`), the only one
    /// deleted. A future date becomes now.
    public func save(_ draft: BodyPhotoDraft, pose: BodyPose, takenAt: Date, replacing: UUID? = nil) async -> Bool {
        guard canReadFiles else { return false }
        do {
            _ = try await service.save(draft.processed, pose: pose, takenAt: min(takenAt, now()), replacing: replacing)
            announce(PhotoText.photoAdded)
            await load()
            await rescheduleReminder()
            return true
        } catch {
            errorMessage = PhotoText.addFailed
            return false
        }
    }

    public func delete(_ photoID: UUID) async -> Bool {
        guard canReadFiles else { return false }
        do {
            try await service.delete(photoID: photoID)
            thumbnails[photoID] = nil
            announce(PhotoText.photoDeleted)
            await load()
            await rescheduleReminder()
            return true
        } catch {
            errorMessage = PhotoText.deleteFailed
            return false
        }
    }

    // MARK: Settings

    /// Turning the lock on asks nothing; turning it off requires a successful authentication. Without a passcode, nothing changes.
    public func setLockEnabled(_ on: Bool) async {
        guard hasPasscode, on != lockSetting, canReadFiles else { return }
        if !on {
            guard await authenticate() else { return }
        }
        lock.setLockEnabled(on)
        lockSetting = on
    }

    /// Writes the export archive, after an authentication if the lock is active; `nil` on failure, or if the section relocked
    /// (or was left) during the write: the archive is then deleted. The view offers it to the Files picker, then calls
    /// `exportFinished`.
    public func exportArchive() async -> URL? {
        guard canReadFiles, !isExporting else { return nil }
        if isLockEnabled {
            guard await authenticate() else { return nil }
        }
        guard canReadFiles else { return nil }
        isExporting = true
        defer { isExporting = false }
        do {
            let url = try await service.exportArchive()
            guard canReadFiles, isInSection else {
                await service.discardExport()
                return nil
            }
            pendingExport = url
            return url
        } catch {
            errorMessage = PhotoText.exportFailed
            return nil
        }
    }

    /// The Files picker closed (saved, canceled or failed): the temporary archive is deleted.
    public func exportFinished(failed: Bool) async {
        pendingExport = nil
        await service.discardExport()
        if failed { errorMessage = PhotoText.exportSaveFailed }
    }

    public func deleteAll() async {
        guard canReadFiles else { return }
        do {
            try await service.deleteAll()
            days = []
            thumbnails = [:]
            errorMessage = nil
            announce(PhotoText.allDeleted)
            await rescheduleReminder()
        } catch {
            errorMessage = PhotoText.deleteAllFailed
        }
    }

    private func announce(_ text: String) {
        announcement = text
        announcementSerial += 1
    }
}
