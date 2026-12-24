import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The reading of the night in French: what each factor said, what is missing, the baseline, then the conclusion of the category,
/// matched to today's session.
enum WhyReading {
    /// From this rounded gap on, HRV is said to be above or below its average.
    private static let hrvThresholdPercent = 5
    /// From this rounded gap on, resting heart rate is said to be up or down.
    private static let heartRateThresholdBpm = 2

    /// Written on screen (« 5 bpm », « 5 h 10 ») or spoken by VoiceOver (« 5 battements par minute », « 5 heures 10 minutes »).
    enum Style {
        case written, spoken
    }

    /// `sleepGoalMinutes`: the sleep goal of the profile; more than an hour below it, the sentence says « tu n'as dormi que ».
    static func make(recovery: DailyRecovery, session: TodaySession, sleepGoalMinutes: Int = SleepGoal.defaultMinutes) -> String {
        make(recovery: recovery, session: session, sleepGoalMinutes: sleepGoalMinutes, style: .written)
    }

    /// The same reading, with the units spelled out: no « bpm » and no « 5 h 10 ».
    static func spokenText(recovery: DailyRecovery, session: TodaySession,
                           sleepGoalMinutes: Int = SleepGoal.defaultMinutes) -> String {
        make(recovery: recovery, session: session, sleepGoalMinutes: sleepGoalMinutes, style: .spoken)
    }

    private static func make(recovery: DailyRecovery, session: TodaySession, sleepGoalMinutes: Int, style: Style) -> String {
        var sentences: [String]
        if recovery.isEstimated {
            sentences = [String(localized: "Pas de données de nuit : ce score vient de ton check-in.", bundle: .module)]
        } else {
            sentences = measured(recovery, sleepGoalMinutes: sleepGoalMinutes, style: style)
        }
        sentences.append(contentsOf: conclusion(recovery.category, session: session))
        return sentences.joined(separator: " ")
    }

    // MARK: - Measured night

    private static func measured(_ recovery: DailyRecovery, sleepGoalMinutes: Int, style: Style) -> [String] {
        let present = recovery.presentFactors
        var sentences: [String] = []
        let clauses = [hrv(recovery, present), restingHeartRate(recovery, present, style),
                       sleep(recovery, present, sleepGoalMinutes, style)].compactMap { $0 }
        if !clauses.isEmpty {
            sentences.append(sentence(from: clauses))
        }
        if let missing = missing(recovery, present, style) {
            sentences.append(missing)
        }
        // With HRV present, the baseline already has at least 5 nights: the plural is safe.
        if present.contains(.hrv), case .calibrating(let nights) = recovery.calibration {
            sentences.append(String(localized: "Ta ligne de base se construit encore : \(nights) nuits sur 14.", bundle: .module))
        }
        return sentences
    }

    /// « Ta variabilité …, ta fréquence … et tu … »: the clauses joined, the first letter capitalized.
    private static func sentence(from clauses: [String]) -> String {
        let joined = WhyContent.list(clauses)
        return joined.prefix(1).uppercased() + joined.dropFirst() + "."
    }

    private static func hrv(_ recovery: DailyRecovery, _ present: [Factor]) -> String? {
        guard present.contains(.hrv), let sdnn = recovery.sdnnMs, let baseline = recovery.sdnnBaselineMs, baseline > 0 else {
            return nil
        }
        let change = WhyContent.rounded((sdnn - baseline) / baseline * 100)
        let percent = PulseFormat.percent("\(abs(change))")
        if change <= -hrvThresholdPercent {
            return String(localized: "ta variabilité cardiaque est \(percent) sous ta moyenne de 14 jours", bundle: .module)
        }
        if change >= hrvThresholdPercent {
            return String(localized: "ta variabilité cardiaque est \(percent) au-dessus de ta moyenne de 14 jours", bundle: .module)
        }
        return String(localized: "ta variabilité cardiaque est proche de ta moyenne de 14 jours", bundle: .module)
    }

    private static func restingHeartRate(_ recovery: DailyRecovery, _ present: [Factor], _ style: Style)
        -> String? {
        guard present.contains(.restingHeartRate), let bpm = recovery.restingHeartRate,
              let baseline = recovery.restingHeartRateBaseline else { return nil }
        let change = WhyContent.rounded(bpm - baseline)
        let amount = switch style {
        case .written: "\(abs(change)) bpm"
        case .spoken: TrendTile.spokenValue(.restingHeartRate, Double(abs(change)))
        }
        if change >= heartRateThresholdBpm {
            return String(localized: "ta fréquence au repos a pris \(amount)", bundle: .module)
        }
        if change <= -heartRateThresholdBpm {
            return String(localized: "ta fréquence au repos a baissé de \(amount)", bundle: .module)
        }
        return String(localized: "ta fréquence au repos est stable", bundle: .module)
    }

    private static func sleep(_ recovery: DailyRecovery, _ present: [Factor], _ goalMinutes: Int, _ style: Style) -> String? {
        guard present.contains(.sleep), let minutes = recovery.asleepMinutes else { return nil }
        let duration = switch style {
        case .written: PulseFormat.duration(minutes: minutes)
        case .spoken: PulseSpoken.duration(seconds: minutes * 60)
        }
        if SleepGoal.isShortNight(asleepMinutes: minutes, goalMinutes: goalMinutes) {
            return String(localized: "tu n'as dormi que \(duration)", bundle: .module)
        }
        return String(localized: "tu as dormi \(duration)", bundle: .module)
    }

    /// When a single factor is missing, or both core signals (score on sleep alone), what the score rests on instead. Recorded sleep
    /// without a sleep factor is an incomplete night (under 3 h, `SleepGoal.isIncompleteNight`): the sentence gives the recorded
    /// duration without saying why (watch left on a table or a really short night, we cannot tell).
    private static func missing(_ recovery: DailyRecovery, _ present: [Factor], _ style: Style) -> String? {
        let absent = Factor.allCases.filter { !present.contains($0) }
        if present == [.sleep] {
            return String(localized: """
                Pas de variabilité ni de fréquence au repos cette nuit : le score repose sur ton sommeil seul. \
                Une montre portée la nuit l'affine.
                """, bundle: .module)
        }
        guard absent.count == 1, let factor = absent.first else { return nil }
        if factor == .sleep, let minutes = recovery.asleepMinutes, SleepGoal.isIncompleteNight(asleepMinutes: minutes) {
            let duration = switch style {
            case .written: PulseFormat.duration(minutes: minutes)
            case .spoken: PulseSpoken.duration(seconds: minutes * 60)
            }
            return String(localized: """
                Seulement \(duration) de sommeil enregistrées, trop peu pour compter. \
                Le score repose sur la variabilité et la fréquence au repos.
                """, bundle: .module)
        }
        switch factor {
        case .hrv:
            return String(localized: "Pas de variabilité cette nuit : le score repose sur le sommeil et la fréquence au repos.",
                          bundle: .module)
        case .restingHeartRate:
            return String(localized: "Pas de fréquence au repos cette nuit : le score repose sur la variabilité et le sommeil.",
                          bundle: .module)
        case .sleep:
            return String(localized: "Pas de sommeil enregistré cette nuit : le score repose sur la variabilité et la fréquence au repos.",
                          bundle: .module)
        }
    }

    // MARK: - Conclusion

    /// The conclusion that talks about the session only holds for a lightened strength session, or one planned as is at an optimal score;
    /// a rest day, a run day, no program or after « Séance d'origine » keeps the neutral sentence.
    private static func conclusion(_ category: RecoveryCategory, session: TodaySession) -> [String] {
        let isStrength = if case .strength = session.plannedDay { true } else { false }
        if isStrength, session.status == .adjusted || (session.status == .planned && category == .optimal) {
            return [sessionConclusion(category)]
        }
        var sentences = [neutralConclusion(category)]
        if session.status == .restored {
            sentences.append(String(localized: "Tu as gardé la séance d'origine.", bundle: .module))
        }
        return sentences
    }

    private static func sessionConclusion(_ category: RecoveryCategory) -> String {
        switch category {
        case .optimal:
            String(localized: "Tu es en pleine forme : la séance prévue reste telle quelle.", bundle: .module)
        case .normal:
            String(localized: "Ta récupération est correcte : la séance reste la même, avec un peu plus de repos.", bundle: .module)
        case .moderateFatigue:
            String(localized: "Ton système nerveux est sous tension : la séance est allégée.", bundle: .module)
        case .overreached:
            String(localized: "Ton corps demande du repos : mobilité douce ou repos complet aujourd'hui.", bundle: .module)
        }
    }

    private static func neutralConclusion(_ category: RecoveryCategory) -> String {
        switch category {
        case .optimal:
            String(localized: "Tu es en pleine forme.", bundle: .module)
        case .normal:
            String(localized: "Ta récupération est correcte.", bundle: .module)
        case .moderateFatigue:
            String(localized: "Ton système nerveux est sous tension : vas-y doucement aujourd'hui.", bundle: .module)
        case .overreached:
            String(localized: "Ton corps demande du repos : mobilité douce ou repos complet aujourd'hui.", bundle: .module)
        }
    }
}
