import Foundation
import Observation
import PulseDomain
import PulseServices

/// Starts, resumes and presents the single live session (spec M4 §14.1, §16), and feeds the « Reprendre la séance » banner of Today
/// and of the Session tab. A single `LiveSessionModel` exists per session.
@MainActor
@Observable
public final class LiveSessionCoordinator {
    /// The saved session, for the « Reprendre la séance » banner; `nil` with no session in progress.
    public private(set) var current: LiveSession?
    public var isPresented = false

    /// The session the banner shows: the open model's, which every gesture on the session screen keeps up to date (set completed, rest
    /// started), otherwise the session reread from the service. `refresh()` aligns the two after a Live Activity button.
    public var bannerSession: LiveSession? {
        guard let current else { return nil }
        guard let live = liveModel?.session, live.id == current.id else { return current }
        return live
    }
    public private(set) var errorMessage: String?
    /// A warning shown only once per device (notifications denied).
    public private(set) var notice: String?
    /// A review request is waiting for the session screen to close (`takePendingReview()`).
    public private(set) var isReviewPending = false

    @ObservationIgnored private let environment: LiveSessionEnvironment
    @ObservationIgnored private var liveModel: LiveSessionModel?
    @ObservationIgnored private var flowModel: FinishFlowModel?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var hasRequestedAuthorization = false

    public init(environment: LiveSessionEnvironment) {
        self.environment = environment
    }

    /// Rereads the saved session: at launch and on return to the foreground. The open model picks up changes made elsewhere (Live
    /// Activity buttons); a session finished elsewhere closes the screen. Returning to the session screen left open is a resume: a
    /// forgotten session offers to be closed there (spec M4 §16).
    public func refresh() async {
        guard !isStarting else { return }
        let stored = await environment.service.current()
        current = stored
        if let stored {
            liveModel?.sync(with: stored)
            if isPresented { await offerToCloseIfForgotten() }
        } else {
            dropModels()
            isPresented = false
        }
    }

    /// Presents the session in progress if there is one, otherwise starts one. A second call during a start is ignored. A new session
    /// asks for notification permission (once per launch) and reports a denial only once per device, as long as the « Fin de repos »
    /// setting is on; presenting an already running session does not touch it.
    public func start(_ launch: SessionLaunch) async {
        guard !isStarting else { return }
        isStarting = true
        let isFresh = await begin(launch)
        isStarting = false
        // The session exists before the system prompt, and the guard is not held while it is displayed.
        if isFresh { await requestNotificationsOnce() }
    }

    /// Presents the session in progress or starts one; true if it was just created.
    private func begin(_ launch: SessionLaunch) async -> Bool {
        if current != nil {
            await presentExisting()
            return false
        }
        do {
            current = try await environment.service.start(launch)
            dropModels()
            errorMessage = nil
            isPresented = true
            return true
        } catch ActiveSessionError.alreadyInProgress {
            // A saved session the banner has not shown yet: we pick it up.
            current = await environment.service.current()
            if current != nil { await presentExisting() }
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu démarrer la séance.", bundle: .module)
        }
        return false
    }

    /// « Reprendre » of the banner, of Today or of the Session tab.
    public func resume() async {
        guard current != nil else { return }
        await presentExisting()
    }

    /// Reopens the session in progress. Left open for more than 3 h, it opens on the forgotten session alert (spec M4 §16).
    private func presentExisting() async {
        await offerToCloseIfForgotten()
        isPresented = true
    }

    /// The forgotten session alert if the service proposes an end time, and if the session is still there once the time is read.
    private func offerToCloseIfForgotten() async {
        guard let suggested = await environment.service.suggestedEnd(), current != nil else { return }
        finishFlow().offerToClose(at: suggested)
    }

    /// « Abandonner » of the banner: keeps the completed sets. A session left open for more than 3 h is closed at the proposed time
    /// (spec M4 §16), otherwise now.
    public func abandonFromBanner() async {
        guard let session = current else { return }
        let endedAt = await environment.service.suggestedEnd() ?? environment.now()
        do {
            let abandoned = try await environment.service.abandon(endedAt: endedAt)
            LiveSessionTips.sessionSaved(abandoned, isPastEntry: session.isPastEntry)
            await liveModel?.discardPhotosIfUnsaved(after: abandoned)
            didFinish()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu abandonner la séance.", bundle: .module)
        }
    }

    /// The model of the session in progress, created once. With no session, an empty session: the screen is only presented with a session.
    public func model() -> LiveSessionModel {
        if let liveModel { return liveModel }
        let now = environment.now()
        let session = current ?? LiveSession(title: "", startedAt: now, lastActionAt: now)
        let model = LiveSessionModel(session: session, environment: environment)
        liveModel = model
        return model
    }

    /// The follow-up of « Terminer » and « Abandonner » for the session in progress, created once with its model.
    public func finishFlow() -> FinishFlowModel {
        if let flowModel { return flowModel }
        let flow = FinishFlowModel(live: model(), onFinished: { [weak self] in self?.didFinish() },
                                   onMinimize: { [weak self] in self?.minimize() },
                                   onReviewWanted: { [weak self] in self?.isReviewPending = true })
        flowModel = flow
        return flow
    }

    /// True when the session screen is presented and sees the rest end live: it then plays the end sound itself, and the end-of-rest
    /// notification stays silent in the foreground. Session minimized (other tab) or rest banner that no longer redraws (screen
    /// covered): false, the notification rings.
    public func isWatchingRestEnd(at now: Date) -> Bool {
        isPresented && liveModel?.isWatchingRestEnd(at: now) == true
    }

    /// The session screen chevron: the screen closes, the session continues (rest, Live Activity) and the « Reprendre la séance » banner
    /// reopens it on the same model.
    public func minimize() {
        guard current != nil else { return }
        liveModel?.restFullScreenDidDisappear()
        isPresented = false
    }

    /// The session is finished or abandoned: no more banner, no more screen, no more model.
    public func didFinish() {
        current = nil
        dropModels()
        isPresented = false
    }

    private func dropModels() {
        // The session screen leaves with its model, and the full-screen timer with it: auto-lock comes back without waiting for the view to
        // disappear.
        liveModel?.restFullScreenDidDisappear()
        liveModel = nil
        flowModel = nil
    }

    /// True once if the saved recap asked for a rating: the caller does it, the request is consumed.
    public func takePendingReview() -> Bool {
        defer { isReviewPending = false }
        return isReviewPending
    }

    public func dismissNotice() {
        notice = nil
    }

    /// The alert of a failed start or abandon was dismissed.
    public func dismissError() {
        errorMessage = nil
    }

    /// The permission only serves the end-of-rest notification here: with « Fin de repos » off in Pulse, nothing is requested or
    /// reported, and the request is left for the day the setting comes back. The notice of a denial is kept in the preferences: it does
    /// not come back on every launch.
    private func requestNotificationsOnce() async {
        guard !hasRequestedAuthorization, await environment.service.restNotificationsEnabled() else { return }
        hasRequestedAuthorization = true
        guard !(await environment.notifications.requestAuthorization()),
              !environment.once.hasHappened(.notificationsDisabledNotice) else { return }
        environment.once.record(.notificationsDisabledNotice)
        notice = String(localized: """
            Notifications désactivées : la fin du repos ne sonnera pas écran verrouillé. Tu peux les activer dans Réglages.
            """, bundle: .module)
    }
}
