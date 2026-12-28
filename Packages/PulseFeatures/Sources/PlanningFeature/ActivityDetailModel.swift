import Foundation
import Observation
import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The detail of a run or a ride read from Apple Health (spec M6 §7): distance, duration, pace, average HR, estimated RPE; the
/// RPE and the note can be corrected. The workout is deleted in Apple Health, not here. A run made with Pulse adds its
/// route and its times per kilometer here (spec V2a §4.5). An activity logged by hand shows its duration and can be deleted
/// here, with the workout Pulse wrote for it in Apple Health.
@MainActor
@Observable
public final class ActivityDetailModel {
    public private(set) var session: WorkoutSession?
    public private(set) var hasLoaded = false
    /// The route of a Pulse run, when it has points or kilometers to show; `nil` otherwise.
    public private(set) var routeTrack: RunTrack?
    /// The GPX of the route, written to a temporary file for « Exporter en GPX »; `nil` without points or if the write fails.
    public private(set) var gpxFileURL: URL?
    public private(set) var errorMessage: String?
    /// The Photos section; `nil` without a photo service, or for an Apple Health workout, which does not accept any.
    public private(set) var photos: SessionPhotosModel?
    public var rpe: Double?
    public var note = ""

    @ObservationIgnored private let environment: PlanningEnvironment
    @ObservationIgnored private let sessionID: UUID

    public init(environment: PlanningEnvironment, sessionID: UUID) {
        self.environment = environment
        self.sessionID = sessionID
    }

    public func load() async {
        do {
            session = try await environment.train.workouts.session(id: sessionID)
            rpe = session?.overallRPE
            note = session?.note ?? ""
            routeTrack = await track(of: session)
            gpxFileURL = await gpxFile(of: routeTrack, session: session)
            photos = makePhotos(for: session)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette séance.", bundle: .module)
        }
        hasLoaded = true
    }

    /// The route of `session` if it is a Pulse run that has a usable one. An unreadable route does not spoil the detail: it is
    /// missing, nothing more.
    private func track(of session: WorkoutSession?) async -> RunTrack? {
        guard let session, session.source == .pulse, session.kind == .run, let tracks = environment.tracks,
              let track = try? await tracks.track(for: session.id), !track.points.isEmpty || !track.splits.isEmpty else { return nil }
        return track
    }

    /// The GPX file of the route, rewritten on each display of the detail, off the main thread; nothing without a point to export. A
    /// write failure only removes the export button.
    private func gpxFile(of track: RunTrack?, session: WorkoutSession?) async -> URL? {
        guard let track, let session, !track.points.isEmpty else { return nil }
        let calendar = environment.calendar
        return await Task.detached(priority: .userInitiated) {
            try? RunGPXFile.write(track, session: session, calendar: calendar)
        }.value
    }

    /// The detail closes: the GPX file (the route, so positions) does not stay in the temporary folder. It is rewritten
    /// on the next display.
    public func discardGPXFile() {
        guard gpxFileURL != nil else { return }
        gpxFileURL = nil
        RunGPXFile.remove(sessionID: sessionID)
    }

    /// The model of the Photos section of `session`, kept if it already exists; `nil` without a service or for a session that does
    /// not accept photos.
    private func makePhotos(for session: WorkoutSession?) -> SessionPhotosModel? {
        guard let session, SessionPhotoRules.acceptsPhotos(session), let service = environment.train.sessionPhotos else {
            return nil
        }
        return photos ?? SessionPhotosModel(service: service, sessionID: session.id, calendar: environment.calendar)
    }

    /// True for an activity logged in Pulse: deleted from this screen, not from the Health app.
    public var isDeletable: Bool {
        session?.kind == .activity && session?.source == .pulse
    }

    /// The title while the session is read, and of a session without one: its sport, otherwise « Course » or « Vélo ».
    public var title: String {
        if let title = session?.title, !title.isEmpty { return title }
        switch session?.kind {
        case .activity: return (session?.activityType ?? .other).localizedName
        case .ride: return String(localized: "Vélo", bundle: .module)
        default: return String(localized: "Course", bundle: .module)
        }
    }

    /// Where the session comes from, under the detail.
    public var originText: String {
        guard let session, session.source == .pulse else {
            return String(localized: "Cet entraînement vient d'Apple Santé. Pour le supprimer, supprime-le dans l'app Santé.",
                          bundle: .module)
        }
        return session.kind == .activity
            ? String(localized: "Cette activité a été notée dans Pulse.", bundle: .module)
            : String(localized: "Cette course a été enregistrée avec Pulse.", bundle: .module)
    }

    /// Deletes the activity and the workout Pulse wrote for it in Apple Health; the other tabs reread, the load drops.
    public func delete() async throws {
        guard isDeletable else { return }
        let deleted = session
        try await environment.train.workouts.delete(id: sessionID)
        defer { environment.train.onDataChanged() }
        if let deleted { await environment.train.activeSession.health?.removeWorkout(of: deleted) }
        session = nil
        photos = nil
    }

    /// True when the RPE or the note differs from what is saved.
    public var hasChanges: Bool {
        guard let session else { return false }
        return rpe != session.overallRPE || trimmedNote != session.note
    }

    /// Saves the RPE and the note on the session just read again.
    public func save() async {
        do {
            guard var fresh = try await environment.train.workouts.session(id: sessionID) else { return }
            fresh.overallRPE = rpe
            fresh.note = trimmedNote
            fresh.updatedAt = environment.now()
            try await environment.train.workouts.save(fresh)
            session = fresh
            errorMessage = nil
            // The session RPE counts in the load: Today and stats are read again.
            environment.train.onDataChanged()
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer tes corrections.", bundle: .module)
        }
    }

    private var trimmedNote: String? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Texts

    /// « mardi 17 novembre à 07:30 ».
    public var dateText: String {
        guard let date = session?.startedAt else { return "" }
        let day = environment.text(of: date) { $0.weekday(.wide).day().month(.wide) }
        let time = environment.text(of: date) { $0.hour().minute() }
        return String(localized: "\(day) à \(time)", bundle: .module)
    }

    /// The measures read, in screen order; a missing measure is omitted. `spokenValue` is what VoiceOver reads.
    public var metrics: [ActivityMetric] {
        guard let session else { return [] }
        var rows: [ActivityMetric] = []
        if let meters = session.distanceMeters, meters > 0 {
            rows.append(ActivityMetric(
                label: String(localized: "Distance", bundle: .module), value: PlanningText.distance(meters: meters),
                spokenValue: PlanningText.distanceSpoken(meters: meters)))
        }
        if let minutes = session.durationMinutes, minutes > 0 {
            let rounded = Int(minutes.rounded())
            rows.append(ActivityMetric(
                label: String(localized: "Durée", bundle: .module), value: PulseFormat.duration(minutes: rounded),
                spokenValue: PulseSpoken.duration(seconds: rounded * 60)))
        }
        if session.kind == .run, let pace = PlanningText.pace(minutes: session.durationMinutes, meters: session.distanceMeters),
           let spoken = PlanningText.paceSpoken(minutes: session.durationMinutes, meters: session.distanceMeters) {
            rows.append(ActivityMetric(label: String(localized: "Allure", bundle: .module), value: pace, spokenValue: spoken))
        }
        if let heartRate = session.averageHeartRate, heartRate > 0 {
            let rounded = Int(heartRate.rounded())
            rows.append(ActivityMetric(
                label: String(localized: "FC moyenne", bundle: .module), value: "\(rounded) bpm",
                spokenValue: PlanningText.heartRateSpoken(rounded)))
        }
        if let estimated = session.estimatedRPE {
            let value = PulseFormat.decimal(estimated, maxFractionDigits: 1)
            rows.append(ActivityMetric(label: String(localized: "Effort estimé", bundle: .module), value: value, spokenValue: value))
        }
        return rows
    }
}

/// A measure of the detail screen: its label, its displayed value and the same value without abbreviation for VoiceOver.
public struct ActivityMetric: Equatable, Sendable {
    public let label: String
    public let value: String
    public let spokenValue: String
}
