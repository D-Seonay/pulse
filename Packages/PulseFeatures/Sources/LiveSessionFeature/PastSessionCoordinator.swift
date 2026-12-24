import Foundation
import Observation
import PulseDomain
import PulseServices

/// Presents the entry of a past session (spec M4 §19.4): the same screen as the live session, on the past sessions service
/// (`ActiveSessionService.pastSessions`), without a banner or resume. It can open during a session in progress.
@MainActor
@Observable
public final class PastSessionCoordinator {
    public var isPresented = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let environment: LiveSessionEnvironment
    @ObservationIgnored private var liveModel: LiveSessionModel?
    @ObservationIgnored private var flowModel: FinishFlowModel?
    @ObservationIgnored private var isStarting = false

    /// `environment.service` is the past sessions service, not the live session one.
    public init(environment: LiveSessionEnvironment) {
        self.environment = environment
    }

    /// Plans the past session and opens the entry screen. An entry left unfinished (screen closed without saving or
    /// canceling) is replaced.
    public func start(_ launch: SessionLaunch) async {
        guard !isStarting, launch.past != nil else { return }
        isStarting = true
        defer { isStarting = false }
        if (await environment.service.current()) != nil {
            _ = try? await environment.service.abandon(endedAt: environment.now())
        }
        do {
            let session = try await environment.service.start(launch)
            liveModel = LiveSessionModel(session: session, environment: environment)
            flowModel = nil
            errorMessage = nil
            isPresented = true
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu ouvrir la saisie.", bundle: .module)
        }
    }

    /// The model of the entry in progress. Without an entry, an empty session: the screen is only presented with an entry.
    public func model() -> LiveSessionModel {
        if let liveModel { return liveModel }
        let now = environment.now()
        let model = LiveSessionModel(session: LiveSession(title: "", startedAt: now, lastActionAt: now, pastEndedAt: now),
                                     environment: environment)
        liveModel = model
        return model
    }

    /// The sequel to « Terminer » and « Annuler la saisie », created once with its model.
    public func finishFlow() -> FinishFlowModel {
        if let flowModel { return flowModel }
        let flow = FinishFlowModel(live: model(), onFinished: { [weak self] in self?.didFinish() })
        flowModel = flow
        return flow
    }

    /// The session is saved or the entry canceled: no more screen, no more model.
    public func didFinish() {
        isPresented = false
        liveModel = nil
        flowModel = nil
    }

    public func dismissError() {
        errorMessage = nil
    }
}
