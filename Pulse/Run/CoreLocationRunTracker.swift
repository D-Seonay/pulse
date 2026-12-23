import CoreLocation
import Foundation
import PulseDomain

/// The run location on top of CoreLocation (spec V2a): live updates tuned for sport, and a background session kept
/// while a run is tracked, so that it continues with the screen locked under the « lorsque l'app est active »
/// permission. Points go out as they are: the accuracy and speed filter is the one in `RunTrackBuilder`. Updates
/// without a position go out too, as states: « immobile » and « indisponible ».
///
/// The background session shows the location arrow: it opens at the first `start(keepsRunningInBackground: true)`
/// and lasts until `stop()` or a start without background (`RunBackgroundSessionStep`). A start with background while
/// it is open (GPS restarted mid-run, often with the screen locked) keeps it and only restarts the updates: iOS
/// only activates a new session in the foreground (#279). A stop that arrived while a start waited for the main thread
/// wins.
actor CoreLocationRunTracker: RunLocationTracking {
    private var updates: Task<Void, Never>?
    private var background: CLBackgroundActivitySession?
    private var continuation: AsyncStream<RunLocationEvent>.Continuation?
    /// Advances on each start and each stop: a start resumed after its wait knows that a more recent call replaced it.
    private var generation = 0

    func authorization() async -> RunLocationAuthorization {
        await LocationPermission.shared.state()
    }

    /// Location service turned off in the settings: the request would never get an answer, the run starts without a
    /// position. The read is done here, off the main thread, which it may block.
    func requestAuthorization() async -> RunLocationAuthorization {
        guard CLLocationManager.locationServicesEnabled() else { return .denied }
        return await LocationPermission.shared.request()
    }

    func isAccuracyReduced() async -> Bool {
        await LocationPermission.shared.isAccuracyReduced()
    }

    /// Replaces a tracking already started: the previous stream ends, the open background session is kept if this start
    /// wants one. The actor is reentrant while the session is created on the main thread: a stop or another start that
    /// arrived meanwhile wins, and this start returns an already finished stream without keeping anything.
    func start(keepsRunningInBackground: Bool) async -> AsyncStream<RunLocationEvent> {
        generation += 1
        let token = generation
        let step = RunBackgroundSessionStep.onStart(hasSession: background != nil,
                                                    keepsRunningInBackground: keepsRunningInBackground)
        var created: CLBackgroundActivitySession?
        if step == .create { created = await MainActor.run { CLBackgroundActivitySession() } }
        guard token == generation else {
            created?.invalidate()
            return AsyncStream { $0.finish() }
        }
        stopUpdates()
        apply(step, created: created)
        let (stream, continuation) = AsyncStream.makeStream(of: RunLocationEvent.self)
        self.continuation = continuation
        updates = Task.detached {
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard !Task.isCancelled else { break }
                    // An update without a position tells the service state: stationary (points are suspended, the signal is not lost)
                    // or position unavailable. The run service needs it to avoid confusing the two.
                    let unavailable = update.locationUnavailable || update.authorizationDenied
                        || update.authorizationDeniedGlobally || update.authorizationRestricted || update.insufficientlyInUse
                    let point = update.location.map(Self.point(from:))
                    for event in Self.events(point: point, stationary: update.stationary, unavailable: unavailable) {
                        continuation.yield(event)
                    }
                }
                // A requested stop cancels the task; without cancellation, the system closed the stream.
                if !Task.isCancelled { logger.error("Flux de localisation de la course terminé par le système") }
            } catch {
                if !Task.isCancelled { logger.failure("Flux de localisation de la course interrompu", error) }
            }
            continuation.finish()
        }
        return stream
    }

    func stop() async {
        generation += 1
        stopUpdates()
        endBackgroundSession()
    }

    /// Stops the position updates and ends their stream; the background session stays.
    private func stopUpdates() {
        updates?.cancel()
        updates = nil
        continuation?.finish()
        continuation = nil
    }

    /// Keeps, opens or closes the background session according to `step`; `created` is the one opened for `.create`.
    private func apply(_ step: RunBackgroundSessionStep, created: CLBackgroundActivitySession?) {
        switch step {
        case .keep, .none: break
        case .create: background = created
        case .end: endBackgroundSession()
        }
    }

    private func endBackgroundSession() {
        background?.invalidate()
        background = nil
    }

    /// What a CoreLocation update becomes for the service: its point if there is one, then « immobile » if the system
    /// says so; without a point, « indisponible » wins over « immobile ». An update with none of this (authorization
    /// request in progress...) delivers nothing.
    static func events(point: RunTrackPoint?, stationary: Bool, unavailable: Bool) -> [RunLocationEvent] {
        if let point { return stationary ? [.point(point), .stationary] : [.point(point)] }
        if unavailable { return [.unavailable] }
        return stationary ? [.stationary] : []
    }

    /// A negative vertical accuracy says the altitude is not known.
    static func point(from location: CLLocation) -> RunTrackPoint {
        let hasAltitude = location.verticalAccuracy >= 0
        return RunTrackPoint(timestamp: location.timestamp, latitude: location.coordinate.latitude,
                             longitude: location.coordinate.longitude, altitude: hasAltitude ? location.altitude : nil,
                             horizontalAccuracy: location.horizontalAccuracy,
                             verticalAccuracy: hasAltitude ? location.verticalAccuracy : nil)
    }
}

/// The location authorization, read and requested on the main thread, where the `CLLocationManager` and its delegate
/// live. The request waits for the user's answer.
@MainActor
private final class LocationPermission: NSObject, CLLocationManagerDelegate {
    static let shared = LocationPermission()

    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<RunLocationAuthorization, Never>] = []

    override private init() {
        super.init()
        manager.delegate = self
    }

    func state() -> RunLocationAuthorization {
        Self.authorization(manager.authorizationStatus)
    }

    /// « Position exacte » turned off for Pulse in the settings: only an approximate position is delivered.
    func isAccuracyReduced() -> Bool {
        manager.accuracyAuthorization == .reducedAccuracy
    }

    func request() async -> RunLocationAuthorization {
        guard manager.authorizationStatus == .notDetermined else { return state() }
        // Without an explanation text, the system never shows the request: it would get no answer.
        guard Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil else { return .denied }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if waiters.count == 1 { manager.requestWhenInUseAuthorization() }
        }
    }

    /// Called when the manager is created then on each change: only an answer wakes the pending request.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let state = state()
            guard state != .notDetermined, !waiters.isEmpty else { return }
            let answered = waiters
            waiters = []
            for waiter in answered { waiter.resume(returning: state) }
        }
    }

    static func authorization(_ status: CLAuthorizationStatus) -> RunLocationAuthorization {
        switch status {
        case .notDetermined: .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: .authorized
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }
}
