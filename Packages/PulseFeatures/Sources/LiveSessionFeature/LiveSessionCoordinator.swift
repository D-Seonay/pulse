import Foundation
import Observation
import PulseDomain
import PulseServices

/// Démarre, reprend et présente l'unique séance en direct (spec M4 §14.1, §16), et alimente le bandeau « Reprendre la séance »
/// de l'accueil et de l'onglet Séance. Un seul `LiveSessionModel` existe par séance.
@MainActor
@Observable
public final class LiveSessionCoordinator {
    /// La séance enregistrée, pour le bandeau « Reprendre la séance » ; `nil` sans séance en cours.
    public private(set) var current: LiveSession?
    public var isPresented = false

    /// La séance que le bandeau montre : celle du modèle ouvert, que chaque geste de l'écran de séance tient à jour (série
    /// validée, repos lancé), sinon la séance relue du service. `refresh()` aligne les deux après un bouton de la Live Activity.
    public var bannerSession: LiveSession? {
        guard let current else { return nil }
        guard let live = liveModel?.session, live.id == current.id else { return current }
        return live
    }
    public private(set) var errorMessage: String?
    /// Un avertissement affiché une seule fois par appareil (notifications refusées).
    public private(set) var notice: String?
    /// Une demande de note attend la fermeture de l'écran de séance (`takePendingReview()`).
    public private(set) var isReviewPending = false

    @ObservationIgnored private let environment: LiveSessionEnvironment
    @ObservationIgnored private var liveModel: LiveSessionModel?
    @ObservationIgnored private var flowModel: FinishFlowModel?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var hasRequestedAuthorization = false

    public init(environment: LiveSessionEnvironment) {
        self.environment = environment
    }

    /// Relit la séance enregistrée : au lancement et au retour au premier plan. Le modèle ouvert reprend les changements faits
    /// ailleurs (boutons de la Live Activity) ; une séance finie ailleurs ferme l'écran. Revenir sur l'écran de séance resté
    /// ouvert est une reprise : une séance oubliée y propose d'être close (spec M4 §16).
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

    /// Présente la séance en cours si elle existe, sinon en démarre une. Un second appel pendant un démarrage est ignoré. Une
    /// séance neuve demande l'autorisation des notifications (une fois par lancement) et signale un refus une seule fois par
    /// appareil, tant que le réglage « Fin de repos » est allumé ; présenter une séance déjà en cours n'y touche pas.
    public func start(_ launch: SessionLaunch) async {
        guard !isStarting else { return }
        isStarting = true
        let isFresh = await begin(launch)
        isStarting = false
        // La séance existe avant la demande système, et le garde n'est pas tenu pendant qu'elle s'affiche.
        if isFresh { await requestNotificationsOnce() }
    }

    /// Présente la séance en cours ou en démarre une ; vrai si elle vient d'être créée.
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
            // Une séance enregistrée que le bandeau n'a pas encore montrée : on la reprend.
            current = await environment.service.current()
            if current != nil { await presentExisting() }
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu démarrer la séance.", bundle: .module)
        }
        return false
    }

    /// « Reprendre » du bandeau, de l'accueil ou de l'onglet Séance.
    public func resume() async {
        guard current != nil else { return }
        await presentExisting()
    }

    /// Rouvre la séance en cours. Laissée ouverte plus de 3 h, elle s'ouvre sur l'alerte de la séance oubliée (spec M4 §16).
    private func presentExisting() async {
        await offerToCloseIfForgotten()
        isPresented = true
    }

    /// L'alerte de la séance oubliée si le service propose une heure de fin, et si la séance est toujours là une fois l'heure lue.
    private func offerToCloseIfForgotten() async {
        guard let suggested = await environment.service.suggestedEnd(), current != nil else { return }
        finishFlow().offerToClose(at: suggested)
    }

    /// « Abandonner » du bandeau : garde les séries validées. Une séance laissée ouverte plus de 3 h se clôt à l'heure proposée
    /// (spec M4 §16), sinon à maintenant.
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

    /// Le modèle de la séance en cours, créé une fois. Sans séance, une séance vide : l'écran n'est présenté qu'avec une séance.
    public func model() -> LiveSessionModel {
        if let liveModel { return liveModel }
        let now = environment.now()
        let session = current ?? LiveSession(title: "", startedAt: now, lastActionAt: now)
        let model = LiveSessionModel(session: session, environment: environment)
        liveModel = model
        return model
    }

    /// La suite de « Terminer » et d'« Abandonner » de la séance en cours, créée une fois avec son modèle.
    public func finishFlow() -> FinishFlowModel {
        if let flowModel { return flowModel }
        let flow = FinishFlowModel(live: model(), onFinished: { [weak self] in self?.didFinish() },
                                   onMinimize: { [weak self] in self?.minimize() },
                                   onReviewWanted: { [weak self] in self?.isReviewPending = true })
        flowModel = flow
        return flow
    }

    /// Vrai quand l'écran de séance est présenté et voit le repos finir en direct : il joue alors lui-même le son de fin, et la
    /// notification de fin de repos se tait au premier plan. Séance réduite (autre onglet) ou bandeau de repos qui ne se
    /// redessine plus (écran recouvert) : faux, la notification sonne.
    public func isWatchingRestEnd(at now: Date) -> Bool {
        isPresented && liveModel?.isWatchingRestEnd(at: now) == true
    }

    /// Le chevron de l'écran de séance : l'écran se ferme, la séance continue (repos, Live Activity) et le bandeau « Reprendre
    /// la séance » la rouvre sur le même modèle.
    public func minimize() {
        guard current != nil else { return }
        liveModel?.restFullScreenDidDisappear()
        isPresented = false
    }

    /// La séance est terminée ou abandonnée : plus de bandeau, plus d'écran, plus de modèle.
    public func didFinish() {
        current = nil
        dropModels()
        isPresented = false
    }

    private func dropModels() {
        // L'écran de séance part avec son modèle, et le minuteur en plein écran avec lui : la veille revient sans attendre la
        // disparition de la vue.
        liveModel?.restFullScreenDidDisappear()
        liveModel = nil
        flowModel = nil
    }

    /// Vrai une fois si le récap enregistré a demandé une note : l'appelant la fait, la demande est consommée.
    public func takePendingReview() -> Bool {
        defer { isReviewPending = false }
        return isReviewPending
    }

    public func dismissNotice() {
        notice = nil
    }

    /// L'alerte d'un démarrage ou d'un abandon raté a été fermée.
    public func dismissError() {
        errorMessage = nil
    }

    /// L'autorisation ne sert ici qu'à la notification de fin de repos : « Fin de repos » coupée dans Pulse, rien n'est demandé
    /// ni signalé, et la demande reste à faire pour le jour où le réglage revient. L'avis d'un refus est retenu dans les
    /// préférences : il ne revient pas à chaque lancement.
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
