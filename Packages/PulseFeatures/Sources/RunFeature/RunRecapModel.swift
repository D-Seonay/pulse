import Foundation
import Observation
import PhotosFeature
import PulseDomain
import PulseServices

/// The recap of a recorded run (spec V2a §4.5): the route, the splits per km, the summary, then the overall RPE and the note.
/// The RPE has no preselected value: without a rated effort, the load uses the estimated RPE (spec §5.2).
@MainActor
@Observable
public final class RunRecapModel {
    /// The values offered, from 1 to 10.
    public static let rpeRange = 1...10

    public let data: RunRecapData
    /// `nil` : « Pas évalué ».
    public var rpe: Int?
    public var note = ""
    public private(set) var isSaving = false
    public private(set) var errorMessage: String?
    /// Started before « Prêt »: distance only counts from the first accurate points.
    public let startedWithoutSignal: Bool
    /// The Photos section of the run; `nil` without a photos service or if the session does not accept any.
    public let photos: SessionPhotosModel?

    @ObservationIgnored private let service: RunSessionService
    /// Closes the run once the recap is saved or the run is deleted.
    @ObservationIgnored var onClose: @MainActor () -> Void = {}

    init(data: RunRecapData, service: RunSessionService, startedWithoutSignal: Bool, sessionPhotos: SessionPhotoService?,
         calendar: Calendar) {
        self.data = data
        self.service = service
        self.startedWithoutSignal = startedWithoutSignal
        photos = SessionPhotoRules.acceptsPhotos(data.session)
            ? sessionPhotos.map { SessionPhotosModel(service: $0, sessionID: data.session.id, calendar: calendar) } : nil
    }

    // MARK: Summary

    public var title: String { data.session.title }

    /// The total moving time, in seconds.
    public var movingSeconds: Int {
        Int(((data.session.durationMinutes ?? 0) * 60).rounded())
    }

    /// `nil` if location was denied.
    public var distanceMeters: Double? { data.session.distanceMeters }

    /// Seconds per km over the whole run; `nil` under 100 m, where pace is meaningless.
    public var averagePace: Int? {
        guard let distance = distanceMeters, distance >= 100, movingSeconds > 0 else { return nil }
        return Int((Double(movingSeconds) / (distance / 1_000)).rounded())
    }

    /// The positive elevation gain, only if the altitude was reliable.
    public var elevationGain: Double? { data.track?.elevationGainMeters }

    /// The average heart rate delivered by the HealthKit workout; it stays local (M8 boundary).
    public var averageHeartRate: Double? { data.session.averageHeartRate }

    public var splits: [RunSplit] { data.track?.splits ?? [] }

    /// The efforts of a guided intervals run, for their pace; empty for a free run or one without a route.
    public var intervalEfforts: [RunIntervalEffort] { data.track?.intervalEfforts ?? [] }

    public var points: [RunTrackPoint] { data.track?.points ?? [] }

    // MARK: Actions

    /// « Enregistrer »: writes the RPE (or its absence) and the note, then closes the run.
    @discardableResult
    public func save() async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.completeRecap(sessionID: data.session.id, rpe: rpe.map(Double.init), note: note)
            errorMessage = nil
            onClose()
            return true
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer le récap.", bundle: .module)
            return false
        }
    }

    /// « Supprimer la course », once confirmed: the session, its route and the workout written to Health disappear.
    @discardableResult
    public func delete() async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.deleteRun(sessionID: data.session.id)
            errorMessage = nil
            onClose()
            return true
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu supprimer la course.", bundle: .module)
            return false
        }
    }
}
