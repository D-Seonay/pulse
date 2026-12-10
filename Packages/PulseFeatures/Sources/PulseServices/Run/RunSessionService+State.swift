import Foundation
import PulseDomain

/// La course en cours dans ce processus : le brouillon (source de vérité, écrit pour la reprise), le calcul de la distance et les
/// repères des cadences.
struct ActiveRun {
    var draft: RunDraft
    var builder: RunTrackBuilder
    /// Vrai si une séance HealthKit tourne : refus de Santé ou échec du départ la laissent de côté.
    var recordsHealth: Bool
    var gps = RunGPSQuality.searching
    /// Vrai dès qu'un point est arrivé pendant cette course : avant, elle cherche encore son signal, elle ne l'a pas perdu.
    var hadFix = false
    /// Le dernier signe de vie de la localisation, à l'horloge du service : un point, ou la reprise après une pause. Le silence
    /// se compte depuis là ; `nil` tant qu'aucun point n'est arrivé.
    var lastSignalAt: Date?
    /// Le système dit l'appareil immobile et suspend ses points : le silence n'est pas une perte de signal. Un point l'efface.
    var isStationary = false
    /// Les relances du flux de localisation depuis le dernier point reçu.
    var locationRestarts = 0
    /// Vrai quand le flux de localisation s'est fermé et que les relances sont épuisées : la course continue au temps.
    var positionUnavailable = false
    var heartRate: Double?
    var lastDraftWrite: Date
    var lastActivityUpdate: Date
    var lastResumeAt: Date?
    /// Le déplacement à partir duquel le dernier rappel d'oubli a été programmé.
    var reminderReference: Date
    /// Progression vers l'objectif au dernier point en mouvement, pour n'annoncer chaque palier qu'une fois.
    var progress: Double?
    /// Avance à chaque pause et reprise : les effets calculés avant ne s'appliquent plus.
    var generation = 0
    /// Le rang du bloc de fractionné déjà annoncé (le nombre de blocs une fois terminé) ; `nil` pour une course libre. Calculé
    /// à la création, à la dernière écriture du brouillon : une course reprise après un crash ne répète pas le bloc en cours,
    /// mais annonce celui où elle est entrée pendant que l'app était morte.
    var intervalIndex: Int?
    /// Les annonces d'allure hors cible, gardées le temps de la course : une course reprise après un crash repart de zéro.
    var paceCoach = RunPaceCoach()
    /// Les points retenus en temps en mouvement, convertis au fil des points : un top ne reconvertit pas toute la course. Tout
    /// est reconverti seulement quand les pauses changent.
    private(set) var samples: [RunSegmentSample] = []
    /// Les pauses avec lesquelles `samples` a été converti.
    private var samplesPauses: [RunPause] = []

    init(draft: RunDraft, builder: RunTrackBuilder? = nil, recordsHealth: Bool, at date: Date) {
        self.draft = draft
        self.builder = builder ?? RunTrackBuilder(startedAt: draft.startedAt)
        self.recordsHealth = recordsHealth
        lastDraftWrite = date
        lastActivityUpdate = date
        lastResumeAt = draft.pauses.last?.end
        reminderReference = draft.startedAt
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        progress = draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance)
        reminderReference = movementReference
        refreshSamples()
        intervalIndex = intervalProgress(at: min(max(draft.updatedAt, draft.startedAt), date)).map { Self.index(of: $0) }
    }

    var sessionID: UUID { draft.sessionID }

    var isPaused: Bool { draft.pauses.last.map { $0.end == nil } ?? false }

    /// `nil` sans localisation : la course n'a que son temps.
    var distance: Double? { draft.locationDenied ? nil : builder.distanceMeters }

    /// Le dernier déplacement, la dernière reprise ou le premier point retenu (à défaut le départ) : le builder ne compte pas le
    /// point qui ouvre un segment.
    var movementReference: Date {
        let firstFix = builder.accepted.first?.timestamp ?? draft.startedAt
        return max(builder.lastMovementAt ?? firstFix, lastResumeAt ?? draft.startedAt, draft.startedAt)
    }

    /// L'oubli n'est surveillé (rappel, alerte « Terminer ») qu'avec la localisation et au moins un point retenu : sans point assez
    /// précis (position approximative, pas de signal), rien ne dit que le coureur ne bouge plus, et la course ne s'arrêterait
    /// qu'à son départ.
    var watchesForgetting: Bool {
        !draft.locationDenied && !builder.accepted.isEmpty
    }

    /// Vrai quand le signal déjà reçu ne donne plus de point : l'état est repassé en recherche.
    var signalLost: Bool {
        gps == .searching && hadFix
    }

    /// Repasse en recherche du signal si aucun point n'est arrivé depuis `RunSessionService.signalLostAfter` ; vrai si l'état
    /// vient de changer. Une course qui attend encore son premier point cherche déjà. Rien n'est déduit du silence en pause
    /// ni quand le système dit l'appareil immobile : il suspend alors ses points sans que le signal soit perdu.
    mutating func dropSignalIfSilent(at date: Date) -> Bool {
        guard gps != .searching, !isPaused, !isStationary, let lastSignalAt,
              date.timeIntervalSince(lastSignalAt) >= RunSessionService.signalLostAfter else { return false }
        gps = .searching
        return true
    }

    /// Vrai tant qu'un fractionné guidé n'est pas terminé, d'après le dernier bloc annoncé.
    var isRunningIntervals: Bool {
        guard let index = intervalIndex, let workout = draft.launch.intervals else { return false }
        return index < workout.blocks.count
    }

    /// Convertit en temps en mouvement les points retenus depuis la dernière fois ; tous, si les pauses ont changé. À appeler
    /// après chaque point, pause ou reprise.
    mutating func refreshSamples() {
        let accepted = builder.accepted.count
        if samplesPauses != draft.pauses || samples.count > accepted {
            samples = []
            samplesPauses = draft.pauses
        }
        guard samples.count < accepted else { return }
        samples += builder.segmentSamples(pauses: draft.pauses, from: samples.count)
    }

    /// Les points en temps en mouvement : ceux déjà convertis s'ils sont à jour, sinon convertis à nouveau.
    private var currentSamples: [RunSegmentSample] {
        guard samplesPauses == draft.pauses, samples.count == builder.accepted.count else {
            return builder.segmentSamples(pauses: draft.pauses)
        }
        return samples
    }

    /// Où en est le fractionné à `date` ; `nil` pour une course libre. Sans localisation, les blocs en distance attendent
    /// « Bloc suivant ».
    func intervalProgress(at date: Date) -> IntervalProgress? {
        guard let workout = draft.launch.intervals else { return nil }
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let samples = draft.locationDenied ? [] : currentSamples
        return IntervalTimeline.progress(of: workout, samples: samples, skips: draft.intervalSkips, movingSeconds: moving)
    }

    /// L'annonce due si le fractionné a changé de bloc depuis la dernière fois ; vide sinon. Quand plusieurs blocs ont passé
    /// d'un coup, seul le dernier est dit.
    mutating func intervalEvents(at date: Date) -> [RunAnnouncementEvent] {
        guard let progress = intervalProgress(at: date) else { return [] }
        let index = Self.index(of: progress)
        guard index != intervalIndex else { return [] }
        intervalIndex = index
        return [.interval(progress)]
    }

    private static func index(of progress: IntervalProgress) -> Int {
        progress.current?.index ?? progress.blockCount
    }

    /// L'annonce d'allure due à `date`, s'il y a une cible et une distance ; vide sinon. À n'appeler que quand rien d'autre n'est
    /// à dire : elle ne couvre ni un km ni un bloc.
    mutating func paceEvents(at date: Date) -> [RunAnnouncementEvent] {
        guard let target = draft.launch.paceTarget, distance != nil else { return [] }
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let alert = paceCoach.alert(target: target, reading: paceReading(target, at: date, moving: moving), movingSeconds: moving)
        return alert.map { [.pace($0)] } ?? []
    }

    /// L'allure du km en cours pour une sortie régulière ; pour un fractionné, celle de l'effort en cours depuis son début.
    private func paceReading(_ target: RunPaceTarget, at date: Date, moving: Double) -> RunPaceReading {
        switch target.kind {
        case .steady:
            return .steady(pace: builder.currentKilometerPace(pauses: draft.pauses, at: date))
        case .effort:
            guard let progress = intervalProgress(at: date), let current = progress.current, current.block.kind == .effort,
                  progress.hasDistance else { return .idle }
            let elapsed = moving - current.startSeconds
            let effort = RunIntervalEffort(repetition: current.block.repetition, seconds: elapsed,
                                           distanceMeters: progress.coveredMeters(of: current))
            return .effort(index: current.index, elapsed: elapsed, pace: effort.paceSecondsPerKm)
        }
    }

    /// Le brouillon est écrit maintenant : il est daté et le repère de la cadence revient à `date`.
    mutating func markDraftWritten(at date: Date) {
        draft.updatedAt = date
        lastDraftWrite = date
    }

    /// Les annonces dues au point d'horodatage `date` : km passé, mi-objectif, objectif atteint.
    mutating func announcementEvents(kilometer: Int?, at date: Date) -> [RunAnnouncementEvent] {
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        let progress = draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance)
        let splits = kilometer == nil ? [] : builder.splits(pauses: draft.pauses, end: date)
        // Le temps annoncé est celui du passage au km, somme des temps par km, pas celui du point qui l'a franchi.
        let crossing = kilometer.map { passed in splits.prefix(passed).reduce(0) { $0 + $1.seconds } } ?? moving
        let events = RunAnnouncementEvent.events(
            kilometer: kilometer, splits: splits, movingSeconds: crossing, previousProgress: self.progress, progress: progress)
        self.progress = progress
        return events
    }
}

extension RunSessionService {
    func snapshot(of active: ActiveRun, at date: Date) -> RunSnapshot {
        let pauses = active.draft.pauses
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: pauses, at: date)
        let distance = active.distance
        return RunSnapshot(
            sessionID: active.sessionID, launch: active.draft.launch, startedAt: active.draft.startedAt, pauses: pauses,
            isPaused: active.isPaused, movingSeconds: moving, distanceMeters: distance,
            currentKilometerPace: distance == nil ? nil : active.builder.currentKilometerPace(pauses: pauses, at: date),
            averagePace: distance == nil ? nil : active.builder.averagePace(pauses: pauses, at: date),
            heartRate: active.heartRate,
            targetProgress: active.draft.launch.targetProgress(movingSeconds: moving, distanceMeters: distance), gps: active.gps,
            locationDenied: active.draft.locationDenied, interval: active.intervalProgress(at: date),
            signalLost: active.signalLost, positionUnavailable: active.positionUnavailable)
    }

    /// En mouvement, le chronomètre système part de `date − temps en mouvement` ; en pause, le temps est figé.
    ///
    /// La péremption glisse : `activityStaleAfter` après cette mise à jour. Tant que la course tourne, les points ou le top de
    /// maintien la repoussent ; après un arrêt forcé de l'app, l'activité se dit interrompue au lieu de laisser tourner le
    /// chrono. Pas de péremption en pause (rien ne tourne). Immobile ou sans localisation, l'app peut être suspendue sans que
    /// la course s'arrête : la péremption s'éloigne (`stationaryActivityStaleAfter`, `unlocatedActivityStaleAfter`, #291).
    func activityState(of active: ActiveRun, at date: Date) -> RunActivityState {
        let pauses = active.draft.pauses
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: pauses, at: date)
        let staleAfter: TimeInterval? = if active.isPaused {
            nil
        } else if active.draft.locationDenied {
            Self.unlocatedActivityStaleAfter
        } else if active.isStationary {
            Self.stationaryActivityStaleAfter
        } else {
            Self.activityStaleAfter
        }
        return RunActivityState(
            sessionID: active.sessionID, title: active.draft.launch.title,
            timerStart: active.isPaused ? nil : date.addingTimeInterval(-moving), frozenElapsedSeconds: Int(moving),
            distanceMeters: active.distance,
            averagePaceSecondsPerKm: active.distance == nil ? nil : active.builder.averagePace(pauses: pauses, at: date),
            isPaused: active.isPaused, interval: activityInterval(of: active, moving: moving, at: date),
            staleDate: staleAfter.map { date.addingTimeInterval($0) })
    }

    /// Le bloc en cours pour la Live Activity, avec sa fin prévue hors pause s'il se mesure en temps ; `nil` pour une course libre
    /// ou un fractionné terminé.
    private func activityInterval(of active: ActiveRun, moving: Double, at date: Date) -> RunActivityInterval? {
        guard let progress = active.intervalProgress(at: date), let current = progress.current else { return nil }
        let endsAt = active.isPaused ? nil : progress.remainingSeconds(at: moving).map { date.addingTimeInterval($0) }
        return RunActivityInterval(block: current.block, repetitions: progress.repetitions, endsAt: endsAt)
    }
}

/// Ce qu'un changement de la course doit faire hors de l'acteur.
struct RunEffects {
    /// La génération de pause de la course quand les effets ont été calculés.
    var generation: Int
    var texts: [String] = []
    var savesDraft = false
    var updatesActivity = false
    var reminder: ReminderChange?
}

enum ReminderChange {
    case schedule(Date)
    case cancel
}
