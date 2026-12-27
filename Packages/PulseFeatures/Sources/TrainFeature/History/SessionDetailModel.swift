import Foundation
import Observation
import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// What prevents saving a session as a routine.
public enum SessionDetailError: Error, Equatable, Sendable {
    /// The session cannot be found.
    case missing
    /// The session has no set besides warm-ups: there is nothing to reuse.
    case nothingToSave
    /// The corrected start and end cannot be saved (`SessionCorrection.timesProblem(now:)`).
    case invalidTimes
}

/// The goal of the day for a recorded set: reached (✓), or missed with what was aimed for.
public enum SessionSetGoal: Equatable, Sendable {
    case reached
    /// `target`: « 80 × 10 », written like the set; `spokenTarget`: « 80 kilos, 10 répétitions ».
    case missed(target: String, spokenTarget: String)
}

/// A set of the session detail screen.
public struct SessionSetLine: Identifiable, Equatable, Sendable {
    public var id: UUID
    /// « 70 × 5 », « 8 » without load, « 45 s » for a held set.
    public var text: String
    public var type: SetType
    public var rpe: Double?
    public var isRecord: Bool
    /// The same set said in words: « 70 kilos, 5 répétitions », « assistance de 15 kilos, 8 répétitions », « 45 secondes ».
    public var spokenText: String
    /// `nil` without a goal: warm-up, drop set, first pass, held set or imported session.
    public var goal: SessionSetGoal?

    public init(id: UUID, text: String, spokenText: String? = nil, type: SetType, rpe: Double?, isRecord: Bool,
                goal: SessionSetGoal? = nil) {
        self.id = id
        self.text = text
        self.spokenText = spokenText ?? text
        self.type = type
        self.rpe = rpe
        self.isRecord = isRecord
        self.goal = goal
    }
}

/// An exercise of the session: its note and its sets, in order.
public struct SessionExerciseBlock: Identifiable, Equatable, Sendable {
    public var exercise: ExerciseReference
    public var name: String
    public var note: String?
    public var sets: [SessionSetLine]
    /// « A1 », « A2 », « A3 »: the marker of the exercise in its superset, `nil` outside a group.
    public var supersetLabel: String?
    /// « kg × rép. », « lb × rép. »: what the numbers of the sets mean, once per exercise; `nil` without a loaded set.
    public var unitText: String?

    public init(exercise: ExerciseReference, name: String, note: String?, sets: [SessionSetLine], supersetLabel: String? = nil,
                unitText: String? = nil) {
        self.exercise = exercise
        self.name = name
        self.note = note
        self.sets = sets
        self.supersetLabel = supersetLabel
        self.unitText = unitText
    }

    public var id: ExerciseReference { exercise }
}

/// The detail of a past session (spec M4 §12), with « Enregistrer comme routine », deletion and correction (spec M6 §8).
@MainActor
@Observable
public final class SessionDetailModel {
    public private(set) var session: WorkoutSession?
    public private(set) var blocks: [SessionExerciseBlock] = []
    public private(set) var muscleLevels: [MuscleMapRegion: Int] = [:]
    /// What VoiceOver reads for the muscle map: « Muscles travaillés par la séance. Pectoraux, intensité forte. … ».
    public private(set) var musclesSpokenText = ""
    /// True once the session has been read, whether it was found or not.
    public private(set) var hasLoaded = false
    public private(set) var isMissing = false
    public private(set) var errorMessage: String?
    /// The Photos section; `nil` without a photos service, or for a session that does not accept any (Apple Health). Created once the
    /// session is read, and kept: reading the session again (after a correction) does not empty the section.
    public private(set) var photos: SessionPhotosModel?
    /// The recap of a mixed session, `nil` for any other session.
    public internal(set) var mixedRecap: MixedRecap?

    @ObservationIgnored let environment: TrainEnvironment
    @ObservationIgnored let sessionID: UUID
    @ObservationIgnored private(set) var directory: ExerciseDirectory
    /// The exercises whose detail screen turns RPE off (Overload, `SPEC.md` §7.8): their RPE is hidden from the rows, not erased.
    @ObservationIgnored private var rpeHidden: Set<ExerciseReference> = []

    public init(environment: TrainEnvironment, sessionID: UUID) {
        self.environment = environment
        self.sessionID = sessionID
        directory = ExerciseDirectory(library: environment.library, userExercises: [])
    }

    /// Reads the session and the user's exercises again. If the read fails, the screen shows an error.
    public func load() async {
        do {
            let userExercises = try await environment.userExercises.all(includeArchived: true)
            directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
            // Hiding is not essential: unreadable settings let the detail screen display, RPE included.
            rpeHidden = ((try? await environment.exerciseSettings.all()) ?? []).rpeDisabledExercises
            session = try await environment.workouts.session(id: sessionID)
            isMissing = session == nil
            photos = makePhotos(for: session)
            blocks = session.map(makeBlocks(of:)) ?? []
            mixedRecap = await makeMixedRecap(of: session)
            muscleLevels = session.map { MuscleIntensity.levels(weights: muscleWeights(of: $0)) } ?? [:]
            musclesSpokenText = session.map { Self.musclesSpokenText(weights: muscleWeights(of: $0)) } ?? ""
            errorMessage = nil
            hasLoaded = true
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette séance.", bundle: .module)
        }
    }

    /// « Muscles travaillés par la séance. Pectoraux, intensité forte. Triceps, intensité moyenne. »
    static func musclesSpokenText(weights: [Muscle: Double]) -> String {
        let summary = MuscleMapSummary.text(levels: MuscleIntensity.byMuscle(weights: weights))
        return String(localized: "Muscles travaillés par la séance. \(summary)", bundle: .module)
    }

    /// True if the session has at least one set besides warm-ups.
    public var canSaveAsRoutine: Bool {
        mixedRecap == nil && (session?.sets.contains { $0.setType != .warmup } ?? false)
    }

    /// Adds the session, taken as a routine, to the active program; without an active program, to a new program « Mon
    /// programme » that becomes active. Returns the program and the routine, which the editor then opens.
    public func saveAsRoutine() async throws -> (programID: UUID, dayID: UUID) {
        guard let session else { throw SessionDetailError.missing }
        guard canSaveAsRoutine else { throw SessionDetailError.nothingToSave }
        guard let profile = try await environment.profiles.load() else { throw ProgramEditorError.noProfile }
        let now = environment.now()
        let existing = try await activeProgram(of: profile)
        let base = existing ?? ProgramEditor.emptyProgram(name: ProgramEditorModel.defaultProgramName, now: now)
        let routine = RoutineFromSession.day(from: session, directory: directory, order: base.days.count)
        let (program, dayID) = ProgramEditor.addDay(named: routineName(of: session), exercises: routine.exercises, to: base, now: now)
        try await environment.programs.save(program)
        let programID = program.id
        try await environment.profiles.update { profile in
            guard profile.activeProgramID != programID else { return }
            profile.activeProgramID = programID
            profile.updatedAt = now
        }
        return (program.id, dayID)
    }

    /// Deletes the session, then recomputes the records it may have set, and deletes its Apple Health workout
    /// (spec M4 §19.5).
    public func delete() async throws {
        let deleted = try await environment.workouts.session(id: sessionID)
        try await environment.workouts.delete(id: sessionID)
        // The session no longer exists: the other tabs reload, even if the records recompute fails afterwards.
        defer { environment.onDataChanged() }
        if let deleted { await environment.activeSession.health?.removeWorkout(of: deleted) }
        _ = try await environment.records.recomputeAll()
        session = nil
        isMissing = true
        blocks = []
        muscleLevels = [:]
        musclesSpokenText = ""
        photos = nil
    }

    /// « lundi 12 octobre 2026 à 18:00 », in the calendar of the environment.
    public var dateText: String {
        guard let date = session?.startedAt else { return "" }
        let day = environment.text(of: date) { $0.weekday(.wide).day().month(.wide).year() }
        let time = environment.text(of: date) { $0.hour().minute() }
        return String(localized: "\(day) à \(time)", bundle: .module)
    }

    /// « 1 h 05 · 12 séries · 4 250 kg · 2 records » (unknown or zero items are omitted; no tonnage for a mixed session).
    public var summaryText: String {
        summary(spoken: false)
    }

    /// « 1 heure 5 minutes, 12 séries, 4 250 kilos, 2 records »: `summaryText` said in words.
    public var summarySpokenText: String {
        summary(spoken: true)
    }

    /// What VoiceOver reads at the top of the detail screen: the date, the marks « importée de Hevy » and « abandonnée », then the
    /// summary said aloud and the goals reached.
    public var headerSpokenText: String {
        guard let session else { return "" }
        var parts = [dateText]
        if session.source == .hevy { parts.append(String(localized: "importée de Hevy", bundle: .module)) }
        if session.status == .abandoned { parts.append(String(localized: "abandonnée", bundle: .module)) }
        parts.append(summarySpokenText)
        if let goals = TrainText.goalsSpoken(goalTally) { parts.append(goals) }
        return parts.joined(separator: ", ")
    }

    private func summary(spoken: Bool) -> String {
        guard let session else { return "" }
        let working = session.sets.filter { $0.setType != .warmup }
        var parts: [String] = []
        if let minutes = HistoryModel.durationMinutes(of: session), minutes > 0 {
            parts.append(spoken ? PulseSpoken.duration(seconds: minutes * 60) : PulseFormat.duration(minutes: minutes))
        }
        parts.append(mixedRecap == nil ? TrainText.sets(working.count) : TrainText.steps(working.count))
        let tonnage = mixedRecap == nil ? SessionTonnage.kilograms(of: session.sets, loadKind: directory.loadKind(of:)) : 0
        if tonnage > 0 { parts.append(spoken ? TrainText.tonnage(tonnage) : HistoryRow.tonnage(tonnage)) }
        let records = working.filter(\.isPersonalRecord).count
        if records > 0 { parts.append(TrainText.records(records)) }
        return parts.joined(separator: spoken ? ", " : " · ")
    }

    // MARK: - Sharing

    /// The share card of the session: for strength training, duration, tonnage, sets and records with the muscle map; for
    /// a run or a ride, distance, duration and pace. `nil` while the session is not read.
    public var shareContent: ShareCardContent? {
        guard let session else { return nil }
        let day = environment.text(of: session.startedAt) { $0.weekday(.wide).day().month(.wide) }
        if session.kind != .strength {
            return Self.enduranceShareContent(of: session, day: day)
        }
        let working = session.sets.filter { $0.setType != .warmup }
        var metrics: [ShareCardMetric] = []
        if let minutes = HistoryModel.durationMinutes(of: session), minutes > 0 {
            let text = PulseFormat.duration(minutes: minutes)
            metrics.append(ShareCardMetric(value: text, label: String(localized: "Durée", bundle: .module), caption: text))
        }
        let tonnage = mixedRecap == nil ? SessionTonnage.kilograms(of: session.sets, loadKind: directory.loadKind(of:)) : 0
        if tonnage > 0 {
            let units = PulseUnits.current
            metrics.append(ShareCardMetric(value: units.weightNumber(tonnage, maxFractionDigits: 0, grouped: true),
                                           label: String(localized: "\(units.weightSymbol) soulevés", bundle: .module),
                                           caption: HistoryRow.tonnage(tonnage)))
        }
        metrics.append(ShareCardMetric(value: "\(working.count)", label: String(localized: "Séries", bundle: .module),
                                       caption: TrainText.sets(working.count)))
        let records = working.filter(\.isPersonalRecord).count
        if records > 0 {
            metrics.append(ShareCardMetric(value: "\(records)", label: String(localized: "Records", bundle: .module),
                                           caption: TrainText.records(records)))
        }
        let highlights = blocks.compactMap { block in
            block.sets.first(where: \.isRecord).map { "\(block.name) : \($0.text)" }
        }
        return ShareCardContent(
            eyebrow: String(localized: "Séance", bundle: .module),
            title: session.title.isEmpty ? String(localized: "Séance", bundle: .module) : session.title,
            subtitle: day, metrics: metrics, highlights: highlights, visual: muscleLevels.isEmpty ? .none : .muscles(muscleLevels))
    }

    /// A run or a bike ride: distance, duration and pace (per km for a run, in km/h for a bike ride).
    static func enduranceShareContent(of session: WorkoutSession, day: String) -> ShareCardContent {
        var metrics: [ShareCardMetric] = []
        let distance = session.distanceMeters.flatMap { $0 > 0 ? $0 : nil }
        if let distance {
            let text = PulseUnits.current.distance(meters: distance, maxFractionDigits: 2)
            metrics.append(ShareCardMetric(value: text, label: String(localized: "Distance", bundle: .module), caption: text))
        }
        let minutes = HistoryModel.durationMinutes(of: session) ?? 0
        if minutes > 0 {
            let text = PulseFormat.duration(minutes: minutes)
            metrics.append(ShareCardMetric(value: text, label: String(localized: "Durée", bundle: .module), caption: text))
        }
        if let distance, distance >= 100, minutes > 0, let speed = speedText(of: session, meters: distance, minutes: minutes) {
            metrics.append(ShareCardMetric(value: speed, label: String(localized: "Allure", bundle: .module), caption: speed))
        }
        if let bpm = session.averageHeartRate {
            let text = PulseFormat.integer(bpm, unit: "bpm")
            metrics.append(ShareCardMetric(value: text, label: String(localized: "FC moyenne", bundle: .module), caption: text))
        }
        let isRide = session.kind == .ride
        let kind = isRide ? String(localized: "Vélo", bundle: .module) : String(localized: "Course", bundle: .module)
        return ShareCardContent(eyebrow: kind, title: session.title.isEmpty ? kind : session.title, subtitle: day, metrics: metrics)
    }

    /// « 5'29"/km » for a run, « 24,5 km/h » for a bike ride.
    nonisolated static func speedText(of session: WorkoutSession, meters: Double, minutes: Int) -> String? {
        let units = PulseUnits.current
        if session.kind == .ride {
            let speed = units.displayedDistance(meters: meters) / (Double(minutes) / 60)
            return "\(PulseFormat.decimal(speed, maxFractionDigits: 1)) \(units.distanceSymbol)/h"
        }
        let secondsPerKm = Double(minutes * 60) / (meters / 1_000)
        guard units.paceSeconds(secondsPerKilometer: secondsPerKm) > 0 else { return nil }
        return units.pace(secondsPerKilometer: secondsPerKm)
    }

    // MARK: - Internal

    /// The model of the Photos section of `session`, kept if it already exists; `nil` without a service or for a session that does not
    /// accept photos.
    private func makePhotos(for session: WorkoutSession?) -> SessionPhotosModel? {
        guard let session, SessionPhotoRules.acceptsPhotos(session), let service = environment.sessionPhotos else { return nil }
        return photos ?? SessionPhotosModel(service: service, sessionID: session.id, calendar: environment.calendar)
    }

    private func activeProgram(of profile: UserProfile) async throws -> Program? {
        guard let id = profile.activeProgramID, let program = try await environment.programs.program(id: id) else { return nil }
        return program.isArchived ? nil : program
    }

    private func routineName(of session: WorkoutSession) -> String {
        let title = session.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? String(localized: "Nouvelle routine", bundle: .module) : title
    }

    /// The sheet of an exercise of the session, opened on its progression.
    public func exerciseSheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        let sheet = ExerciseSheetModel(environment: environment, reference: reference)
        sheet.tab = .progression
        return sheet
    }

    /// The left-hand marker of each set: « É » for a warm-up, then 1, 2, 3… for the other sets, in order.
    static func setMarkers(_ types: [SetType]) -> [String] {
        var count = 0
        return types.map { type in
            guard type != .warmup else { return String(localized: "É", bundle: .module, comment: "Warm-up set marker") }
            count += 1
            return "\(count)"
        }
    }

    /// The exercises in the order of their first set, each with all its sets, warm-ups included, and its superset marker
    /// (« A1 ») read from its first working set.
    private func makeBlocks(of session: WorkoutSession) -> [SessionExerciseBlock] {
        var order: [ExerciseReference] = []
        var setsByExercise: [ExerciseReference: [WorkoutSet]] = [:]
        for set in session.sets.sorted(by: { $0.order < $1.order }) {
            if setsByExercise[set.exercise] == nil { order.append(set.exercise) }
            setsByExercise[set.exercise, default: []].append(set)
        }
        let labels = SupersetLabel.labels(for: order.map { reference in
            setsByExercise[reference]?.first { $0.setType != .warmup }?.supersetGroup
        })
        return order.enumerated().map { position, reference in
            let sets = setsByExercise[reference] ?? []
            let note = session.exerciseNotes.first { $0.exercise == reference }?.text
            return SessionExerciseBlock(
                exercise: reference, name: directory.name(of: reference, fallback: sets.first?.exerciseName ?? ""),
                note: note?.isEmpty == false ? note : nil, sets: sets.map(line(for:)), supersetLabel: labels[position],
                unitText: Self.unitText(of: sets))
        }
    }

    private func line(for set: WorkoutSet) -> SessionSetLine {
        let loadKind = directory.loadKind(of: set.exercise)
        return SessionSetLine(id: set.id, text: Self.text(of: set), spokenText: TrainText.spokenSet(of: set, loadKind: loadKind),
                              type: set.setType, rpe: rpeHidden.contains(set.exercise) ? nil : set.rpe,
                              isRecord: set.isPersonalRecord,
                              goal: Self.goal(of: set, loadKind: loadKind))
    }

    /// « 70 × 5 » (the load in the displayed unit); without load « 8 »; a held set « 45 s », a cardio set
    /// « 20 min · 3,2 km »; « — » when nothing was entered.
    static func text(of set: WorkoutSet, units: PulseUnits = .current) -> String {
        let weight = set.actualWeightKg ?? 0
        let load = units.weightNumber(weight, maxFractionDigits: 2)
        if let reps = set.actualReps, reps > 0 {
            return weight > 0 ? "\(load) × \(reps)" : "\(reps)"
        }
        if let seconds = set.durationSeconds, seconds > 0 {
            let distance = set.distanceMeters.map { " \u{00B7} " + SetDistanceText.written(meters: $0, units: units) } ?? ""
            return (weight > 0
                ? "\(load) × \(PulseFormat.restDuration(seconds: seconds))"
                : PulseFormat.restDuration(seconds: seconds)) + distance
        }
        return "—"
    }

    /// 1 per working set for a primary muscle, 0.5 for a secondary one (spec M3 §6.3); an unknown reference is ignored.
    private func muscleWeights(of session: WorkoutSession) -> [Muscle: Double] {
        var weights: [Muscle: Double] = [:]
        for set in session.sets where set.setType != .warmup {
            guard let info = directory.info(set.exercise) else { continue }
            for muscle in info.primaryMuscles { weights[muscle, default: 0] += 1 }
            for muscle in info.secondaryMuscles where !info.primaryMuscles.contains(muscle) { weights[muscle, default: 0] += 0.5 }
        }
        return weights
    }
}

extension SessionDetailModel {
    /// The exercises of the session and their correctable sets, in order, for the correction sheet.
    public var correctableBlocks: [(name: String, setIDs: [UUID])] {
        blocks.compactMap { block in
            let ids = block.sets.filter { $0.type != .warmup }.map(\.id)
            return ids.isEmpty ? nil : (block.name, ids)
        }
    }
}
