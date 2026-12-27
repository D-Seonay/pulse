import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The « Aucune » choice for pains: one more pill than the domain's areas, which clears them.
enum PainChoice: Hashable {
    case area(PainArea)
    case none

    static func selection(for areas: [PainArea]) -> Set<PainChoice> {
        areas.isEmpty ? [.none] : Set(areas.map(PainChoice.area))
    }

    /// « Aucune » tapped while areas are checked clears them; an area tapped unchecks « Aucune ».
    static func areas(from selection: Set<PainChoice>, previous: [PainArea]) -> [PainArea] {
        if selection.contains(.none), !previous.isEmpty { return [] }
        return PainArea.allCases.filter { selection.contains(.area($0)) }
    }
}

/// One day of a template's suggested week, for the M to S preview on its card.
struct WeekPreviewDay: Equatable {
    enum Kind: Equatable {
        case strength
        case run
        case rest
    }

    let weekday: Weekday
    let kind: Kind
}

enum ProgramWeekPreview {
    /// Seven days, Monday to Sunday, read from the program as adoption gives it: sessions moved off the imposed rests, outings
    /// from the slider added. A day without a session or with an unknown identifier is a rest. A mixed day (runs and stations,
    /// in place of a run of the week) counts with the runs, not with strength.
    static func days(of program: Program) -> [WeekPreviewDay] {
        let daysByID = Dictionary(program.days.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Weekday.allCases.map { weekday in
            guard program.weekLayout.indices.contains(weekday.index), let dayID = program.weekLayout[weekday.index],
                  let day = daysByID[dayID] else { return WeekPreviewDay(weekday: weekday, kind: .rest) }
            return WeekPreviewDay(weekday: weekday, kind: day.kind == .strength && !day.isMixed ? .strength : .run)
        }
    }

    /// The number of sessions actually placed in the week.
    static func sessionCount(_ days: [WeekPreviewDay]) -> Int {
        days.filter { $0.kind != .rest }.count
    }

    /// « PPL 3 jours, 3 séances de musculation, Lundi : musculation, … »: a template's row read as a single element.
    static func choiceLabel(for choice: ProgramChoice) -> String {
        [choice.template.name.localized, OnboardingCopy.weekSummary(strength: choice.plan.strength, runs: choice.plan.runs),
         accessibilityLabel(for: choice.plan.week)].joined(separator: ", ")
    }

    /// « Lundi : musculation, mardi : repos, … », read by VoiceOver in place of the seven initials.
    static func accessibilityLabel(for days: [WeekPreviewDay]) -> String {
        days.map { "\($0.weekday.onboardingName) : \($0.kind.localizedName)" }.joined(separator: ", ")
    }
}

extension WeekPreviewDay.Kind {
    /// The pictogram that doubles the preview's color: a dumbbell, a runner; `nil` for a rest, drawn dashed.
    var systemImage: String? {
        switch self {
        case .strength: "dumbbell.fill"
        case .run: "figure.run"
        case .rest: nil
        }
    }

    var localizedName: String {
        switch self {
        case .strength: String(localized: "musculation", bundle: .module)
        case .run: String(localized: "course", bundle: .module)
        case .rest: String(localized: "repos", bundle: .module)
        }
    }
}

extension Weekday {
    /// The day's initial in the app's language (« M » for Tuesday as for Wednesday in French, « T » and « W » in English).
    var onboardingInitial: String { localizedInitial() }

    var onboardingName: String {
        switch self {
        case .monday: String(localized: "Lundi", bundle: .module)
        case .tuesday: String(localized: "Mardi", bundle: .module)
        case .wednesday: String(localized: "Mercredi", bundle: .module)
        case .thursday: String(localized: "Jeudi", bundle: .module)
        case .friday: String(localized: "Vendredi", bundle: .module)
        case .saturday: String(localized: "Samedi", bundle: .module)
        case .sunday: String(localized: "Dimanche", bundle: .module)
        }
    }
}

extension PainArea {
    var onboardingName: String {
        switch self {
        case .shoulders: String(localized: "Épaules", bundle: .module)
        case .lowerBack: String(localized: "Lombaires", bundle: .module)
        case .knees: String(localized: "Genoux", bundle: .module)
        case .wrists: String(localized: "Poignets", bundle: .module)
        }
    }
}

/// A row of « Ta ligne de base »: « Variabilité cardiaque — 54 ms ± 9 », or the HRV waiting for its baseline.
struct BaselineRow: Equatable {
    let title: String
    let value: String
    let deviation: String?
    /// True for the HRV whose baseline does not exist yet: the text explains the wait instead of giving a measure.
    var isPending = false

    /// The number of nights with a valid SDNN needed for HRV to count in the score (`HRVBaseline.minimumNights`).
    static let hrvNightsNeeded = 5

    /// Only the rows for which the baseline has a value. A measured score without HRV (`recovery.missingFactors`) that does
    /// not yet have its 5 nights keeps its HRV row, pending: « ligne de base en cours, 3 sur 5 nuits ».
    static func rows(from baseline: BaselineSummary, recovery: DailyRecovery? = nil) -> [BaselineRow] {
        var rows: [BaselineRow] = []
        if let nights = pendingHRVNights(recovery) {
            rows.append(BaselineRow(
                title: hrvTitle,
                value: String(localized: "ligne de base en cours, \(nights) sur \(hrvNightsNeeded) nuits", bundle: .module),
                deviation: nil, isPending: true))
        } else if let mean = baseline.hrvMeanMs {
            rows.append(BaselineRow(
                title: hrvTitle, value: PulseFormat.integer(mean, unit: "ms"), deviation: deviation(baseline.hrvDeviationMs)))
        }
        if let mean = baseline.restingHeartRateMean {
            rows.append(BaselineRow(
                title: String(localized: "Fréquence au repos", bundle: .module),
                value: PulseFormat.integer(mean, unit: "bpm"), deviation: deviation(baseline.restingHeartRateDeviation)))
        }
        if let minutes = baseline.sleepMeanMinutes {
            rows.append(BaselineRow(
                title: String(localized: "Sommeil moyen", bundle: .module),
                value: PulseFormat.duration(minutes: minutes), deviation: nil))
        }
        return rows
    }

    /// The nights counted for HRV when the measured score did without it for lack of a baseline; otherwise `nil`.
    static func pendingHRVNights(_ recovery: DailyRecovery?) -> Int? {
        guard let recovery, !recovery.isEstimated, recovery.missingFactors.contains(.hrv),
              case .calibrating(let nights) = recovery.calibration, nights < hrvNightsNeeded else { return nil }
        return nights
    }

    private static var hrvTitle: String {
        String(localized: "Variabilité cardiaque", bundle: .module)
    }

    private static func deviation(_ value: Double?) -> String? {
        value.map { "± \(PulseFormat.integer($0, unit: nil))" }
    }
}

/// The « Aujourd'hui » card of the first score: the planned session, then what the score changes in it.
struct TodayPreview: Equatable {
    let title: String
    let lines: [String]
}

enum OnboardingCopy {
    /// Today's session and what the score changes in it: the reasons for the engine's adjustments, or « rien à alléger ». A rest
    /// day names the next session. Without a program (« Je construis le mien ») or without a plan read: no card.
    static func todayPreview(plan: PlannedDay?, recovery: DailyRecovery) -> TodayPreview? {
        switch plan {
        case nil, .noProgram:
            return nil
        case .rest(let next):
            let title = String(localized: "Repos aujourd'hui", bundle: .module)
            guard let next else { return TodayPreview(title: title, lines: []) }
            let weekday = next.weekday.onboardingName.lowercased()
            return TodayPreview(
                title: title, lines: [String(localized: "Prochaine séance : \(next.day.name), \(weekday).", bundle: .module)])
        case .strength(let day), .run(let day):
            let reasons = recovery.adjustments.map(\.reason)
            let nothing = String(localized: "Rien à alléger : la séance reste comme prévu.", bundle: .module)
            return TodayPreview(title: day.name, lines: reasons.isEmpty ? [nothing] : reasons)
        }
    }

    /// « 2 séances de musculation et 1 sortie »: a template's week, as its adoption will give it (on the goals screen, that of
    /// the recommended template: `OnboardingModel.weekProposal`). A part at zero is not written; a week with no place says so.
    static func weekSummary(strength: Int, runs: Int) -> String {
        let strengthPart = String(localized: "\(strength) séances de musculation", bundle: .module)
        let runsPart = String(localized: "\(runs) sorties", bundle: .module)
        switch (strength > 0, runs > 0) {
        case (true, true): return String(localized: "\(strengthPart) et \(runsPart)", bundle: .module)
        case (true, false): return strengthPart
        case (false, true): return runsPart
        case (false, false): return String(localized: "Aucune séance placée", bundle: .module)
        }
    }

    /// The title of the templates whose week fits in the requested sessions per week.
    static func fittingProgramsTitle(sessions: Int) -> String {
        String(localized: "Dans tes \(sessions) séances par semaine", bundle: .module)
    }

    /// The title of the templates that alone have more sessions than requested.
    static var largerProgramsTitle: String {
        String(localized: "Demandent plus de séances", bundle: .module)
    }

    /// « Adopter Full Body »: the button says which program it adopts.
    static func adoptTitle(programName: String) -> String {
        String(localized: "Adopter \(programName)", bundle: .module)
    }

    /// « 1 routine reste hors de la semaine : tu pourras la placer plus tard. »; `nil` when all routines are placed.
    static func unplacedRoutines(_ count: Int) -> String? {
        switch count {
        case ...0: nil
        case 1: String(localized: "1 routine reste hors de la semaine : tu pourras la placer plus tard.", bundle: .module)
        default: String(localized: "\(count) routines restent hors de la semaine : tu pourras les placer plus tard.", bundle: .module)
        }
    }

    /// Why the check-in replaces the measured score: Apple Health skipped on screen 2, or not enough nights for the baseline.
    /// Apple Health skipped, access will be requested from Pulse (« Connecter Apple Santé », in Settings): iOS does not list
    /// the app in Settings › Health until it has been asked. Access requested, it may have been denied without HealthKit
    /// saying so: the sentence says where to check it, like Settings.
    static func calibrationExplanation(healthSkipped: Bool) -> String {
        if healthSkipped {
            return String(
                localized: """
                    Sans Apple Santé, Pulse estime ta récupération avec trois questions. Tu pourras connecter Apple Santé plus tard \
                    dans Profil › Paramètres.
                    """,
                bundle: .module)
        }
        return String(
            localized: """
                Pulse n'a pas assez de nuits pour mesurer ta récupération. Tes réponses donnent une première estimation, \
                qu'un score mesuré remplacera dès que ta ligne de base sera prête. Apple Santé ne dit pas à Pulse si l'accès \
                est refusé : vérifie-le dans Santé → Partage → Apps → Pulse.
                """,
            bundle: .module)
    }

    /// The sentence under the morning notification switch: nothing while it is on; when off, where to turn it back on; when
    /// iOS denied it, the denial too, instead of passing over it in silence.
    static func notificationNote(isOn: Bool, declined: Bool) -> String? {
        guard !isOn else { return nil }
        return declined
            ? String(localized: "Notifications refusées. Activables plus tard dans Profil › Paramètres.", bundle: .module)
            : String(localized: "Activable plus tard dans Profil › Paramètres.", bundle: .module)
    }

    /// « Estimé » for a score from the check-in, « En calibration (9 nuits) » while the HRV baseline is being built.
    static func marker(for recovery: DailyRecovery) -> String? {
        if recovery.isEstimated { return String(localized: "Estimé", bundle: .module) }
        if case .calibrating(let nights) = recovery.calibration {
            return String(localized: "En calibration (\(nights) nuits)", bundle: .module)
        }
        return nil
    }

    // MARK: - VoiceOver

    /// The unit of an entered measure, to say it after the field's title.
    enum MeasureUnit: Equatable {
        case centimeters
        case kilograms
        case pounds

        /// The unit of the entered weight: the app's.
        init(weightIn units: PulseUnits) {
            self = units.weightUnit == .lb ? .pounds : .kilograms
        }

        /// « centimètres », « kilos », « livres ».
        var spokenName: String {
            switch self {
            case .centimeters: String(localized: "centimètres", bundle: .module)
            case .kilograms: String(localized: "kilos", bundle: .module)
            case .pounds: String(localized: "livres", bundle: .module)
            }
        }
    }

    /// The profile weight (in kilos) as the field shows it, in the app's unit; `nil` without weight.
    static func displayedBodyWeight(_ kilograms: Double?, units: PulseUnits) -> Double? {
        kilograms.map { units.editableWeight(kilograms: $0) }
    }

    /// The weight typed in the app's unit, converted to kilos for the profile; `nil` clears the weight.
    static func storedBodyWeight(_ displayed: Double?, units: PulseUnits) -> Double? {
        displayed.map { units.kilograms(displayed: $0) }
    }

    /// « Entre une taille entre 100 et 250 centimètres. »: the bounds of Settings (`HeightLimits`). In feet and inches, the
    /// menus already keep the height within these bounds.
    static var invalidHeightMessage: String {
        let range = HeightLimits.centimeters
        let low = Int(range.lowerBound)
        let high = Int(range.upperBound)
        return String(localized: "Entre une taille entre \(low) et \(high) centimètres.", bundle: .module)
    }

    /// « Entre un poids entre 20 et 400 kilos. », « … entre 45 et 881 livres. »: the bounds of a weigh-in
    /// (`BodyService.weightRange`) in the field's unit, rounded inward in pounds, so that a value announced as valid really
    /// is.
    static func invalidWeightMessage(units: PulseUnits) -> String {
        let range = BodyService.weightRange
        let low = units.displayedWeightNumber(units.displayedWeight(kilograms: range.lowerBound).rounded(.up), maxFractionDigits: 0)
        let high = units.displayedWeightNumber(units.displayedWeight(kilograms: range.upperBound).rounded(.down),
                                               maxFractionDigits: 0)
        let name = MeasureUnit(weightIn: units).spokenName
        return String(localized: "Entre un poids entre \(low) et \(high) \(name).", bundle: .module)
    }

    /// « Ton score est prêt : 58 sur 100, fatigue modérée », followed by « estimé » for a score from the check-in.
    static func scoreReadyAnnouncement(recovery: DailyRecovery) -> String {
        var text = String(localized: "Ton score est prêt : \(scoreSummary(recovery))", bundle: .module)
        if recovery.isEstimated { text += ", " + estimatedWord }
        return text
    }

    /// « Ta récupération ce matin : 58 sur 100, fatigue modérée, estimé »: the title, gauge, category and status pill read as
    /// a single element. A baseline under construction is said « en calibration, 9 nuits ».
    static func scoreAccessibility(recovery: DailyRecovery) -> String {
        var text = String(localized: "Ta récupération ce matin : \(scoreSummary(recovery))", bundle: .module)
        if recovery.isEstimated {
            text += ", " + estimatedWord
        } else if case .calibrating(let nights) = recovery.calibration {
            let count = PulseSpoken.count(nights, singular: String(localized: "nuit", bundle: .module),
                                          plural: String(localized: "nuits", bundle: .module))
            text += ", " + String(localized: "en calibration, \(count)", bundle: .module)
        }
        return text
    }

    /// « Taille, en centimètres », « Poids actuel, en kilos »: the field's unit, which the screen shows next to the input.
    static func measureLabel(title: String, unit: MeasureUnit) -> String {
        String(localized: "\(title), en \(unit.spokenName)", bundle: .module)
    }

    /// « 3 séances par semaine » for the « 3 » pill.
    static func sessionsPerWeekLabel(_ count: Int) -> String {
        let sessions = PulseSpoken.count(count, singular: String(localized: "séance", bundle: .module),
                                         plural: String(localized: "séances", bundle: .module))
        return String(localized: "\(sessions) par semaine", bundle: .module)
    }

    private static var estimatedWord: String {
        String(localized: "estimé", bundle: .module)
    }

    /// « 58 sur 100, fatigue modérée »: the score rounded and clamped to 0…100, then the category in lowercase.
    private static func scoreSummary(_ recovery: DailyRecovery) -> String {
        let score = recovery.score.isFinite ? Int(min(max(recovery.score, 0), 100).rounded()) : 0
        let category = recovery.category.localizedName.lowercased()
        return String(localized: "\(PulseSpoken.outOf(score, 100)), \(category)", bundle: .module)
    }
}
