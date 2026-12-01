import Foundation
import Observation
import PulseDomain
import PulseServices

/// L'écran de la course, du départ au récap (spec V2a §4.2, §4.3, §4.5). L'état de la course en cours vient du coordinateur, qui
/// suit le service ; le modèle garde ce qui n'appartient qu'à l'écran : le signal GPS du départ, l'action en cours et l'erreur.
@MainActor
@Observable
public final class RunModel {
    public enum Phase: Equatable {
        case start(RunLaunch)
        case running
        case recap(RunRecapModel)

        public static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case let (.start(left), .start(right)): left == right
            case (.running, .running): true
            case let (.recap(left), .recap(right)): left === right
            default: false
            }
        }
    }

    public private(set) var phase: Phase
    /// Le signal du départ ; `nil` avant la première valeur.
    public private(set) var gps: RunGPSQuality?
    /// « Position exacte » est coupée pour Pulse : la position approximative ne mesure pas la distance, l'écran l'explique.
    public private(set) var locationApproximate = false
    public private(set) var isBusy = false
    public private(set) var errorMessage: String?
    /// Mémorisé par appareil : coupé ici, il l'est aussi dans Paramètres.
    public var announcesKilometres: Bool {
        didSet { environment.preferences.setAnnouncesKilometres(announcesKilometres) }
    }

    /// Le premier bloc d'un fractionné guidé, à dire à VoiceOver à l'arrivée sur l'écran de course quand les annonces vocales
    /// sont coupées ; lu une seule fois par `takeStartAnnouncement()`.
    @ObservationIgnored private var startAnnouncement: String?
    /// Le flux du signal s'est terminé sans valeur : la localisation est refusée.
    private var previewDenied = false
    /// Parti avant « Prêt » : la distance ne compte qu'à partir des premiers points précis, et le récap le dit.
    private var startedWithoutSignal = false
    @ObservationIgnored private weak var coordinator: RunCoordinator?
    @ObservationIgnored private let environment: RunEnvironment

    init(phase: Phase, coordinator: RunCoordinator) {
        self.phase = phase
        self.coordinator = coordinator
        environment = coordinator.environment
        announcesKilometres = coordinator.environment.preferences.announcesKilometres
    }

    public var calendar: Calendar { environment.calendar }

    /// La course en cours, telle que le coordinateur la suit.
    public var snapshot: RunSnapshot? {
        coordinator?.current
    }

    /// L'objectif affiché : celui du départ, puis celui de la course en cours.
    public var launch: RunLaunch? {
        switch phase {
        case .start(let launch): launch
        case .running: snapshot?.launch
        case .recap: nil
        }
    }

    public var recap: RunRecapModel? {
        if case .recap(let recap) = phase { recap } else { nil }
    }

    public var locationDenied: Bool {
        switch phase {
        case .start: previewDenied
        case .running: snapshot?.locationDenied ?? false
        case .recap: false
        }
    }

    /// La ligne « Localisation refusée : seul le temps est enregistré. », au départ et pendant la course.
    public var locationNotice: String? {
        locationDenied ? RunText.locationDenied : nil
    }

    /// L'explication de la position approximative, avec le chemin vers les réglages ; `nil` si la localisation est refusée,
    /// déjà expliqué par `locationNotice`.
    public var approximateNotice: String? {
        locationApproximate && !locationDenied ? RunText.locationApproximate : nil
    }

    /// Relit la précision permise : à l'ouverture de l'écran et au retour dans l'app, les réglages ont pu changer.
    public func refreshLocationAccuracy() async {
        locationApproximate = await environment.service.isLocationApproximate()
    }

    // MARK: Départ

    /// Suit le signal GPS de l'écran de départ jusqu'au départ ou à l'annulation. Le flux se termine aussitôt, sans valeur, quand
    /// la localisation est refusée.
    public func watchGPS() async {
        guard case .start = phase else { return }
        var received = false
        let qualities = await environment.service.gpsPreview()
        // L'aperçu a demandé l'autorisation : la précision accordée est connue.
        await refreshLocationAccuracy()
        for await quality in qualities {
            received = true
            gps = quality
        }
        if !received, !Task.isCancelled, case .start = phase { previewDenied = true }
    }

    /// Arrête le suivi du signal quand l'écran de départ disparaît.
    public func cancelPreview() async {
        await environment.service.cancelPreview()
    }

    /// « Partir » : le signal n'a pas besoin d'être prêt.
    public func start() async {
        guard case .start(let launch) = phase, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        startedWithoutSignal = !previewDenied && gps != .ready
        do {
            let snapshot = try await environment.service.start(launch)
            errorMessage = nil
            // La voix dit le premier bloc dès le départ ; sans elle, VoiceOver le dit.
            if !announcesKilometres, let progress = snapshot.interval {
                startAnnouncement = RunText.spokenText(for: .interval(progress))
            }
            coordinator?.showRunning(snapshot)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu démarrer la course.", bundle: .module)
        }
    }

    /// « Annuler » de l'écran de départ.
    public func cancel() async {
        await environment.service.cancelPreview()
        coordinator?.close()
    }

    // MARK: Course

    /// Le km passé à dire à VoiceOver ; `nil` quand les annonces vocales le disent déjà, pour ne pas l'entendre deux fois.
    func kilometerAnnouncement(from previous: Double?, to current: Double?) -> String? {
        announcesKilometres ? nil : RunText.kilometerPassed(from: previous, to: current)
    }

    /// Le bloc où vient d'entrer le fractionné, à dire à VoiceOver ; `nil` quand les annonces vocales le disent déjà.
    func intervalAnnouncement() -> String? {
        guard !announcesKilometres, let progress = snapshot?.interval else { return nil }
        return RunText.spokenText(for: .interval(progress))
    }

    /// Le premier bloc à dire à VoiceOver au départ, une seule fois ; `nil` ensuite, pour une course libre ou quand les annonces
    /// vocales le disent déjà.
    func takeStartAnnouncement() -> String? {
        defer { startAnnouncement = nil }
        return startAnnouncement
    }

    /// « Bloc suivant » : termine le bloc `index` du fractionné, celui affiché, et passe au suivant. Sans effet si ce bloc vient
    /// de finir de lui-même : l'écran pouvait avoir une seconde de retard.
    public func skipIntervalBlock(index: Int) async {
        guard phase == .running else { return }
        await environment.service.skipIntervalBlock(index: index)
        coordinator?.update(await environment.service.current())
    }

    public func pause() async {
        guard phase == .running else { return }
        await environment.service.pause()
        coordinator?.update(await environment.service.current())
    }

    public func resume() async {
        guard phase == .running else { return }
        await environment.service.resume()
        coordinator?.update(await environment.service.current())
    }

    /// « Terminer », une fois confirmé : la course est enregistrée et le récap s'ouvre.
    public func finish() async {
        guard phase == .running, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let data = try await environment.service.finish()
            errorMessage = nil
            coordinator?.showRecap(data)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu terminer la course.", bundle: .module)
        }
    }

    /// Réduit l'écran de course : la course continue, le bandeau « Reprendre la course » la rouvre.
    public func minimize() {
        coordinator?.isPresented = false
    }

    // MARK: Transitions du coordinateur

    func showRunning() {
        phase = .running
    }

    func showRecap(_ data: RunRecapData) {
        let recap = RunRecapModel(data: data, service: environment.service, startedWithoutSignal: startedWithoutSignal,
                                  sessionPhotos: environment.sessionPhotos, calendar: environment.calendar)
        recap.onClose = { [weak coordinator] in coordinator?.close() }
        phase = .recap(recap)
    }
}
