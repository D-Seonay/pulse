import Foundation
import Observation
import PulseDomain
import PulseServices

/// The run screen, from start to recap (spec V2a §4.2, §4.3, §4.5). The run state comes from the coordinator, which follows the service;
/// the model keeps only what belongs to the screen: the start GPS signal, the current action and the error.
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
    /// The start signal; `nil` before the first value.
    public private(set) var gps: RunGPSQuality?
    /// « Position exacte » is off for Pulse: the approximate location does not measure distance, the screen explains it.
    public private(set) var locationApproximate = false
    public private(set) var isBusy = false
    public private(set) var errorMessage: String?
    /// Remembered per device: turned off here, it is also off in Settings.
    public var announcesKilometres: Bool {
        didSet { environment.preferences.setAnnouncesKilometres(announcesKilometres) }
    }

    /// The first block of a guided intervals run, to be said to VoiceOver on arrival on the run screen when spoken announcements
    /// are off; read only once by `takeStartAnnouncement()`.
    @ObservationIgnored private var startAnnouncement: String?
    /// The signal stream ended with no value: location is denied.
    private var previewDenied = false
    /// Started before « Prêt »: distance counts only from the first precise points, and the recap says so.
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

    /// The run in progress, as the coordinator follows it.
    public var snapshot: RunSnapshot? {
        coordinator?.current
    }

    /// The displayed goal: the start's, then the run in progress's.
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

    /// The line « Localisation refusée : seul le temps est enregistré. », at start and during the run.
    public var locationNotice: String? {
        locationDenied ? RunText.locationDenied : nil
    }

    /// The explanation of the approximate location, with the path to the settings; `nil` if location is denied, already
    /// explained by `locationNotice`.
    public var approximateNotice: String? {
        locationApproximate && !locationDenied ? RunText.locationApproximate : nil
    }

    /// Rereads the allowed accuracy: when the screen opens and on return to the app, the settings may have changed.
    public func refreshLocationAccuracy() async {
        locationApproximate = await environment.service.isLocationApproximate()
    }

    // MARK: Start

    /// Follows the GPS signal of the start screen until the start or cancellation. The stream ends right away, with no value, when
    /// location is denied.
    public func watchGPS() async {
        guard case .start = phase else { return }
        var received = false
        let qualities = await environment.service.gpsPreview()
        // The preview asked for authorization: the granted accuracy is known.
        await refreshLocationAccuracy()
        for await quality in qualities {
            received = true
            gps = quality
        }
        if !received, !Task.isCancelled, case .start = phase { previewDenied = true }
    }

    /// Stops tracking the signal when the start screen goes away.
    public func cancelPreview() async {
        await environment.service.cancelPreview()
    }

    /// « Partir »: the signal does not need to be ready.
    public func start() async {
        guard case .start(let launch) = phase, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        startedWithoutSignal = !previewDenied && gps != .ready
        do {
            let snapshot = try await environment.service.start(launch)
            errorMessage = nil
            // The voice says the first block from the start; without it, VoiceOver says it.
            if !announcesKilometres, let progress = snapshot.interval {
                startAnnouncement = RunText.spokenText(for: .interval(progress))
            }
            coordinator?.showRunning(snapshot)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu démarrer la course.", bundle: .module)
        }
    }

    /// « Annuler » on the start screen.
    public func cancel() async {
        await environment.service.cancelPreview()
        coordinator?.close()
    }

    // MARK: Run

    /// The km passed, to say to VoiceOver; `nil` when spoken announcements already say it, so it is not heard twice.
    func kilometerAnnouncement(from previous: Double?, to current: Double?) -> String? {
        announcesKilometres ? nil : RunText.kilometerPassed(from: previous, to: current)
    }

    /// The block the intervals just entered, to say to VoiceOver; `nil` when spoken announcements already say it.
    func intervalAnnouncement() -> String? {
        guard !announcesKilometres, let progress = snapshot?.interval else { return nil }
        return RunText.spokenText(for: .interval(progress))
    }

    /// The first block to say to VoiceOver at start, only once; `nil` afterwards, for a free run or when spoken announcements
    /// already say it.
    func takeStartAnnouncement() -> String? {
        defer { startAnnouncement = nil }
        return startAnnouncement
    }

    /// « Bloc suivant »: ends interval block `index`, the one displayed, and moves to the next. No effect if that block just ended
    /// by itself: the screen could be a second late.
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

    /// « Terminer », once confirmed: the run is saved and the recap opens.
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

    /// Minimizes the run screen: the run continues, the « Reprendre la course » banner reopens it.
    public func minimize() {
        coordinator?.isPresented = false
    }

    // MARK: Coordinator transitions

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
