import Foundation
import Observation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The three tabs of the exercise detail screen.
public enum ExerciseSheetTab: String, CaseIterable, Sendable {
    case technique
    case progression
    case alternatives
}

/// An exercise's detail screen: technique, progression from the history and alternatives (spec M4 §10.2).
@MainActor
@Observable
public final class ExerciseSheetModel {
    /// The number of sessions in « Dernières séances ».
    private static let recentSessionCount = 10
    private static let chartDays = 90
    private static let changeDays = 30
    /// Muscle map levels: primary at the highest, secondary at half.
    private static let primaryWeight = 4.0
    private static let secondaryWeight = 2.0

    public let reference: ExerciseReference
    public var tab: ExerciseSheetTab = .technique
    public private(set) var info: ExerciseInfo?
    /// For a custom exercise, the exercise itself, to edit or archive.
    public private(set) var userExercise: UserExercise?
    public private(set) var painReminder: String?
    public private(set) var currentOneRepMax: Double?
    public private(set) var oneRepMaxChange30Days: Double?
    public private(set) var bestSet: BestSet?
    public private(set) var chart: [ChartPoint] = []
    public private(set) var recentSessions: [ExerciseHistoryLine] = []
    public private(set) var alternatives: [ExerciseInfo] = []
    /// The exercise's plateau, if there is one (fatigue and deloads set aside); `nil` otherwise.
    public private(set) var plateau: ExercisePlateau?
    /// A variant on the same movement plane that can be done with the profile's equipment, for the plateau lead.
    public private(set) var plateauVariant: ExerciseInfo?
    public private(set) var increment: Double = 2.5
    /// The note from the last session with the exercise: the next session carries it onto the card (« banc cran 3 »).
    public private(set) var pinnedNote: String?
    public internal(set) var errorMessage: String?
    /// The projected trend of the estimated 1RM (issue #150); `.unavailable` without load × reps.
    public internal(set) var trendState: ExerciseTrendState = .unavailable
    /// The dotted curve, from now to +12 weeks; empty without a positive trend.
    public internal(set) var projection: [ChartPoint] = []
    /// True when the trend starts from the first session for lack of training age: the detail screen prompts to enter it.
    public internal(set) var asksTrainingAge = false
    /// The exercise's settings: bar, RPE, progression, long-term goal; `nil` while nothing is set.
    public internal(set) var exerciseSettings: ExerciseSettings?
    /// Where the long-term goal stands; `nil` without a goal.
    public internal(set) var goalStatus: LongTermGoalStatus?

    @ObservationIgnored let environment: TrainEnvironment
    /// The exercise's sessions read at the last load, to locate a new goal without rereading everything.
    @ObservationIgnored var history: [WorkoutSession] = []
    @ObservationIgnored var trendFit: StrengthTrend.Fit?
    /// The state wanted by the last tap on the star, until it is saved.
    private var pendingFavorite: Bool?
    @ObservationIgnored private var isSavingFavorite = false

    public init(environment: TrainEnvironment, reference: ExerciseReference) {
        self.environment = environment
        self.reference = reference
    }

    /// Rereads the exercise, the profile, the settings, the records and the history. If a read fails, the detail screen keeps its
    /// last state and shows an error.
    public func load() async {
        do {
            let userExercises = try await environment.userExercises.all(includeArchived: true)
            let directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
            let profile = try await environment.profiles.load()
            let settings = try await environment.exerciseSettings.settings(for: reference)
            let records = try await environment.personalRecords.records(for: reference)
            // Only the exercise's sessions, whole (#291): the curve, the trend, the note, the last sessions and the plateau only look
            // at them, and the detail screen no longer pulls the whole history on each opening. A mixed session (100 wall balls
            // timed between two runs) is no history for the exercise: it is left out.
            let days = ((try? await environment.programs.programs(includeArchived: true)) ?? []).flatMap(\.days)
            let daysByID = Dictionary(days.map { ($0.id, $0) }) { first, _ in first }
            let sessions = try await environment.workouts.sessions(containing: [reference], from: .distantPast, to: .distantFuture)
                .filter { !MixedSessionShape.isMixed($0, days: daysByID) }
            info = directory.info(reference)
            userExercise = userExercises.first { .user(id: $0.id) == reference }
            alternatives = (info?.content?.alternatives ?? []).compactMap { directory.info(.content(id: $0)) }.filter(\.isActive)
            painReminder = painReminder(for: info, profile: profile)
            increment = info.map { IncrementResolver.increment(for: $0, settings: settings, profile: profile) } ?? increment
            currentOneRepMax = records.filter { $0.kind == .estimatedOneRepMax }.map(\.value).max()
            exerciseSettings = settings
            applyHistory(of: sessions)
            history = sessions
            applyTrend(profile: profile)
            pinnedNote = sessions.filter { $0.status != .inProgress }.sorted { $0.startedAt > $1.startedAt }
                .lazy.compactMap { RecentExerciseSession($0, exercise: self.reference) }.first?.note
            plateau = PlateauDetector.plateau(for: reference, in: sessions, loadKind: info?.loadKind ?? .external,
                                              now: environment.now(), calendar: environment.calendar)
            plateauVariant = plateau == nil ? nil
                : ReplacementPlanner.alternatives(for: reference, directory: directory, profile: profile, excluding: []).first
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette fiche.", bundle: .module)
        }
    }

    /// Saves the exercise's increment, rounded to the quarter kilo between 0.25 and 20 kg (to the quarter pound in pounds). The
    /// other settings are kept.
    public func setIncrement(_ kg: Double) async {
        let previous = increment
        let clamped = IncrementStore.clamped(kg)
        increment = clamped
        do {
            exerciseSettings = try await IncrementStore(settings: environment.exerciseSettings)
                .save(clamped, for: reference, now: environment.now())
            errorMessage = nil
        } catch {
            increment = previous
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer l'incrément.", bundle: .module)
        }
    }

    /// True when the exercise is a favorite, or is about to be: the star follows the last tap without waiting for the write.
    public var isFavorite: Bool {
        pendingFavorite ?? storedFavorite
    }

    /// Makes the exercise a favorite, or removes it, keeping its other settings. The star changes right away; writes follow
    /// each other, one at a time, until they catch up with the last tap. If a write fails, the star goes back to the saved
    /// state and an error is shown.
    public func toggleFavorite() async {
        pendingFavorite = !isFavorite
        // A write in progress will pick up the new state when it ends: two crossed writes could end up out of order.
        guard !isSavingFavorite else { return }
        isSavingFavorite = true
        defer {
            isSavingFavorite = false
            pendingFavorite = nil
        }
        while let wanted = pendingFavorite, wanted != storedFavorite {
            do {
                exerciseSettings = try await FavoriteStore(settings: environment.exerciseSettings)
                    .save(wanted, for: reference, now: environment.now())
                errorMessage = nil
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu enregistrer le favori.", bundle: .module)
                return
            }
        }
    }

    private var storedFavorite: Bool {
        exerciseSettings?.isFavorite ?? false
    }

    /// The muscle map regions: primary at level 4, secondary at level 2.
    public var muscleLevels: [MuscleMapRegion: Int] {
        guard let info else { return [:] }
        var weights: [Muscle: Double] = [:]
        for muscle in info.secondaryMuscles { weights[muscle] = Self.secondaryWeight }
        for muscle in info.primaryMuscles { weights[muscle] = Self.primaryWeight }
        return MuscleIntensity.levels(weights: weights)
    }

    /// The curve summary for VoiceOver: number of sessions, first and last point, in words. `nil` without a point.
    public var chartSummary: String? {
        guard let first = chart.first, let last = chart.last else { return nil }
        let sessions = TrainText.sessions(chart.count)
        let start = pointText(first)
        let name = Self.oneRepMaxName
        guard chart.count > 1 else { return String(localized: "\(name), \(sessions) : \(start).", bundle: .module) }
        return String(localized: "\(name), \(sessions) : \(start), puis \(pointText(last)).", bundle: .module)
    }

    /// The curve's audio graph: date axis, estimated maximum axis in the displayed unit (kilos or pounds) and one series; `nil`
    /// without a point.
    public var chartDescriptor: PulseChartDescriptor? {
        guard let summary = chartSummary else { return nil }
        let units = PulseUnits.current
        let unitName = PulseSpoken.weightUnitName(units: units)
        let values = chart.map { units.displayedWeight(kilograms: $0.value) }
        let (low, high) = (values.min() ?? 0, values.max() ?? 0)
        let name = Self.oneRepMaxName
        return PulseChartDescriptor(
            title: name, summary: summary, xAxis: .dates(title: String(localized: "Date", bundle: .module)),
            yAxis: .init(title: String(localized: "\(name), en \(unitName)", bundle: .module), unit: unitName,
                         range: low < high ? low...high : (low - 1)...(high + 1),
                         valueText: { PulseSpoken.displayedWeight(Self.rounded($0), units: units) }),
            series: [.init(name: name, points: chart.map { .init(date: $0.date, y: units.displayedWeight(kilograms: $0.value)) })],
            calendar: environment.calendar)
    }

    /// A curve point spoken in words: the date « 26 octobre » and the value « 80 kilos ».
    public func pointSpoken(_ point: ChartPoint) -> (label: String, value: String) {
        (PulseSpoken.date(point.date, calendar: environment.calendar), PulseSpoken.kilos(Self.rounded(point.value)))
    }

    /// « Maximum estimé sur une répétition »: the 1RM, spoken in words.
    static var oneRepMaxName: String {
        String(localized: "Maximum estimé sur une répétition", bundle: .module)
    }

    /// « 80 kilos »; « aucune valeur » without a loaded session.
    public var oneRepMaxSpokenText: String {
        currentOneRepMax.map { PulseSpoken.kilos(Self.rounded($0)) } ?? String(localized: "aucune valeur", bundle: .module)
    }

    /// « en hausse de 2,5 kilos en 30 jours », « en baisse de 2 kilos en 30 jours », « inchangé en 30 jours »; `nil` without a
    /// session from 30 days ago or more.
    public var oneRepMaxChangeSpokenText: String? {
        guard let change = oneRepMaxChange30Days else { return nil }
        let kilos = PulseSpoken.kilos(Self.rounded(abs(change)))
        if Self.rounded(change) > 0 { return String(localized: "en hausse de \(kilos) en 30 jours", bundle: .module) }
        if Self.rounded(change) < 0 { return String(localized: "en baisse de \(kilos) en 30 jours", bundle: .module) }
        return String(localized: "inchangé en 30 jours", bundle: .module)
    }

    /// « 72,5 kilos, 5 répétitions »; « aucune série » without a set.
    public var bestSetSpokenText: String {
        bestSet?.spokenText ?? String(localized: "aucune série", bundle: .module)
    }

    private nonisolated static func rounded(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    private func pointText(_ point: ChartPoint) -> String {
        String(localized: "\(PulseSpoken.kilos(Self.rounded(point.value))) le \(dateText(point.date))", bundle: .module)
    }

    /// « 26 octobre », in the environment's calendar.
    public func dateText(_ date: Date) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current,
                                     calendar: environment.calendar, timeZone: environment.calendar.timeZone)
        return date.formatted(style.day().month(.wide))
    }

    /// The environment's calendar, for the dates in the plateau text.
    var calendar: Calendar { environment.calendar }

    /// The detail screen model of another exercise, for example an alternative.
    public func sheet(for reference: ExerciseReference) -> ExerciseSheetModel {
        ExerciseSheetModel(environment: environment, reference: reference)
    }

    /// The detail screen of a muscle worked by the exercise.
    public func muscleDetail(for muscle: Muscle) -> MuscleDetailModel {
        MuscleDetailModel(environment: environment, muscle: muscle)
    }

    /// The edit form of the custom exercise; `nil` for a content exercise.
    public func editor() -> CustomExerciseModel? {
        userExercise.map { CustomExerciseModel(environment: environment, draft: nil, editing: $0) }
    }

    // MARK: - Internal

    /// The curve, the last sessions (without RPE if it is turned off on the detail screen), the best set and the 30-day change.
    func applyHistory(of sessions: [WorkoutSession]) {
        let now = environment.now()
        let history = ExerciseHistory(sessions: sessions, exercise: reference, loadKind: info?.loadKind ?? .external)
        chart = day(offset: -Self.chartDays, from: now).map(history.chart(since:)) ?? []
        recentSessions = history.lines(limit: Self.recentSessionCount, showsRPE: rpeEnabled)
        bestSet = history.bestSet
        oneRepMaxChange30Days = day(offset: -Self.changeDays, from: now)
            .flatMap(history.bestEstimate(before:))
            .flatMap { baseline in currentOneRepMax.map { $0 - baseline } }
    }

    private func day(offset: Int, from date: Date) -> Date? {
        environment.calendar.date(byAdding: .day, value: offset, to: date)
    }

    /// The exercise's risk areas that the user declared painful, in one sentence; `nil` without an overlap.
    private func painReminder(for info: ExerciseInfo?, profile: UserProfile?) -> String? {
        let risks = Set(info?.content?.riskAreas ?? [])
        let areas = PainArea.allCases.filter { risks.contains($0) && (profile?.painAreas.contains($0) ?? false) }
        guard !areas.isEmpty else { return nil }
        let names = areas.map(\.reminderName).formatted(.list(type: .and).locale(PulseLocale.current))
        return String(localized: "Tu as signalé : \(names). Cet exercice peut les solliciter : ajuste la charge ou prends une alternative.",
                      bundle: .module)
    }
}

private extension PainArea {
    /// The area written out in full, plural and lowercase, for a sentence.
    var reminderName: String {
        switch self {
        case .shoulders: String(localized: "épaules", bundle: .module)
        case .lowerBack: String(localized: "lombaires", bundle: .module)
        case .knees: String(localized: "genoux", bundle: .module)
        case .wrists: String(localized: "poignets", bundle: .module)
        }
    }
}
