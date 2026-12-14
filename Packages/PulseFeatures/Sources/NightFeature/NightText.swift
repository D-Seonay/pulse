import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Une ligne de la répartition : la phase, ses minutes, sa part de la nuit (0…1) et l'écart à la moyenne (« +12 min »).
struct BreakdownRow: Equatable, Identifiable {
    var stage: SleepStage
    var minutes: Int
    var share: Double
    var delta: String?

    var id: SleepStage { stage }

    /// Les lignes n'existent que pour une nuit à phases : le reste sans phase s'y nomme « Sans phase ».
    var name: String { NightText.stageName(stage, hasStages: true) }
}

/// Les textes de l'écran Nuit, affichés et parlés. Vocabulaire neutre : l'écran montre, il ne diagnostique pas.
enum NightText {
    // MARK: - Affichés

    /// « Nuit du 19 au 20 nov. », « Nuit du 31 oct. au 1 nov. » : du soir au jour de réveil. En anglais « Night of Nov 19–20 »,
    /// « Night of Oct 31–Nov 1 ».
    static func title(_ night: NightSleep, calendar: Calendar) -> String {
        let evening = calendar.date(byAdding: .day, value: -1, to: night.day) ?? night.day
        let sameMonth = calendar.component(.month, from: evening) == calendar.component(.month, from: night.day)
        guard PulseLocale.isFrench() else {
            let start = PulseDateText.formatted(evening, calendar: calendar, french: "d MMM", template: "MMMd")
            let end = PulseDateText.formatted(night.day, calendar: calendar, french: "d MMM", template: sameMonth ? "d" : "MMMd")
            return String(localized: "Nuit du \(start) au \(end)", bundle: .module)
        }
        let start = formatted(evening, calendar: calendar, format: sameMonth ? "d" : "d MMM")
        let end = formatted(night.day, calendar: calendar, format: "d MMM")
        return String(localized: "Nuit du \(start) au \(end)", bundle: .module)
    }

    /// « Endormi à 23:10 · Réveillé à 06:50 · 1 réveil ».
    static func times(_ night: NightSleep, calendar: Calendar) -> String {
        let asleep = PulseDateText.time(night.fellAsleep, calendar: calendar)
        let awake = PulseDateText.time(night.wokeUp, calendar: calendar)
        return String(localized: "Endormi à \(asleep) · Réveillé à \(awake) · \(awakenings(night.awakenings))", bundle: .module)
    }

    /// « 23:10 → 06:50 · 1 réveil » : la même ligne en court, sur l'écran ; VoiceOver garde `times`.
    static func shortTimes(_ night: NightSleep, calendar: Calendar) -> String {
        let asleep = PulseDateText.time(night.fellAsleep, calendar: calendar)
        let awake = PulseDateText.time(night.wokeUp, calendar: calendar)
        return String(localized: "\(asleep) → \(awake) · \(awakenings(night.awakenings))", bundle: .module)
    }

    /// « Objectif 8 h · 50 min de moins », « Objectif 8 h atteint ».
    static func goalGap(asleepMinutes: Int, goalMinutes: Int) -> String {
        // Une nuit incomplète (moins de 3 h enregistrées, #197) ne se mesure pas à l'objectif.
        guard !SleepGoal.isIncompleteNight(asleepMinutes: asleepMinutes) else { return incompleteNight }
        let goal = PulseFormat.duration(minutes: goalMinutes)
        guard asleepMinutes < goalMinutes else { return String(localized: "Objectif \(goal) atteint", bundle: .module) }
        let missing = PulseFormat.duration(minutes: goalMinutes - asleepMinutes)
        return String(localized: "Objectif \(goal) · \(missing) de moins", bundle: .module)
    }

    /// Ce qui remplace l'écart à l'objectif quand trop peu de sommeil est enregistré : la nuit ne compte ni dans le score ni
    /// dans la dette.
    static var incompleteNight: String {
        String(localized: "Trop peu de sommeil enregistré pour compter", bundle: .module)
    }

    /// « 3 h 40 de retard sur 7 nuits », « Aucun retard de sommeil sur 7 nuits » : la dette pondérée des 7 nuits (`SleepDebt`).
    static func sleepDebt(minutes: Int) -> String {
        guard minutes > 0 else { return String(localized: "Aucun retard de sommeil sur 7 nuits", bundle: .module) }
        return String(localized: "\(PulseFormat.duration(minutes: minutes)) de retard sur 7 nuits", bundle: .module)
    }

    /// « 3 heures 40 minutes de retard de sommeil sur 7 nuits ».
    static func spokenSleepDebt(minutes: Int) -> String {
        guard minutes > 0 else { return sleepDebt(minutes: 0) }
        return String(localized: "\(spokenMinutes(minutes)) de retard de sommeil sur 7 nuits", bundle: .module)
    }

    /// « Coucher régulier, à ± 25 min sur 14 nuits » ; assez régulier ou irrégulier selon `BedtimeRegularity.level` ; sans écart,
    /// « à la même heure ».
    static func regularity(minutes: Int) -> String {
        let gap = PulseFormat.duration(minutes: minutes)
        let nights = BedtimeRegularity.windowNights
        guard minutes != 0 else { return String(localized: "Coucher régulier, à la même heure sur \(nights) nuits", bundle: .module) }
        switch BedtimeRegularity.level(minutes: minutes) {
        case .regular: return String(localized: "Coucher régulier, à ± \(gap) sur \(nights) nuits", bundle: .module)
        case .fairlyRegular: return String(localized: "Coucher assez régulier, à ± \(gap) sur \(nights) nuits", bundle: .module)
        case .irregular: return String(localized: "Coucher irrégulier, à ± \(gap) sur \(nights) nuits", bundle: .module)
        }
    }

    /// « aucun réveil », « 1 réveil », « 3 réveils ».
    static func awakenings(_ count: Int) -> String {
        switch count {
        case 0: String(localized: "aucun réveil", bundle: .module)
        case 1: String(localized: "1 réveil", bundle: .module)
        default: String(localized: "\(count) réveils", bundle: .module)
        }
    }

    /// « 20 % ».
    static func share(_ share: Double) -> String {
        PulseFormat.integer(share * 100, unit: "%")
    }

    /// « +12 min », « −5 min » ; rien sans moyenne ou quand l'écart arrondi est nul.
    static func delta(minutes: Int, average: Double?) -> String? {
        guard let average, average.isFinite else { return nil }
        let difference = Double(minutes) - average
        guard Int(difference.rounded()) != 0 else { return nil }
        return PulseFormat.signedInteger(difference, unit: "min")
    }

    /// « Aussi compté : 18:05–18:30, 25 min ».
    static func otherBlock(_ block: SleepBlock, calendar: Calendar) -> String {
        let start = PulseDateText.time(block.start, calendar: calendar)
        let end = PulseDateText.time(block.end, calendar: calendar)
        let duration = PulseFormat.duration(minutes: block.asleepMinutes)
        return String(localized: "Aussi compté : \(start)–\(end), \(duration)", bundle: .module)
    }

    /// Le nom d'une phase dans l'écran Nuit. Le reste « sans phase » d'une nuit à phases se nomme « Sans phase » : à côté de
    /// Profond, Léger et Paradoxal, « Endormi » laisserait croire à une phase de plus. Sans phases, il reste « Endormi ».
    static func stageName(_ stage: SleepStage, hasStages: Bool) -> String {
        guard hasStages, stage == .asleepUnspecified else { return stage.displayName }
        return String(localized: "Sans phase", bundle: .module)
    }

    /// Les rangées de l'hypnogramme, de haut en bas : Éveil, Paradoxal, Léger, Profond, puis Sans phase si la nuit en a. Le
    /// temps sans phase a sa propre rangée, sous l'échelle des phases : il n'est ni du léger ni une profondeur connue. Sans
    /// phases, deux rangées : Éveil et Endormi.
    static func hypnogramRows(_ night: NightSleep) -> [SleepStage] {
        guard night.hasStages else { return [.awake, .asleepUnspecified] }
        return SleepStage.chartOrder + (showsUnspecifiedRow(night) ? [.asleepUnspecified] : [])
    }

    /// Vrai quand le temps sans phase du bloc principal d'une nuit à phases dure au moins une minute une fois arrondi : le seuil
    /// de la répartition, qui compte en minutes entières. Quelques secondes d'un échantillon iPhone n'ouvrent pas de rangée.
    static func showsUnspecifiedRow(_ night: NightSleep) -> Bool {
        let seconds = night.segments.filter { $0.stage == .asleepUnspecified }
            .reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        return (seconds / 60).rounded() > 0
    }

    static var noStagesNote: String {
        // swiftlint:disable:next line_length
        String(localized: "Ta source n'envoie pas les phases de sommeil à Apple Santé : seuls l'endormissement, le réveil et la durée sont connus.",
               bundle: .module)
    }

    static var emptyNote: String {
        String(localized: "Aucune nuit enregistrée ces 60 derniers jours.", bundle: .module)
    }

    /// Profond, léger, paradoxal, éveil, puis endormi sans phase s'il y en a. La part se calcule sur la somme des lignes ;
    /// vide quand la source ne donne pas de phases.
    static func breakdownRows(_ detail: NightDetail) -> [BreakdownRow] {
        let night = detail.night
        guard night.hasStages else { return [] }
        let averages = detail.averages
        var rows = [BreakdownRow(stage: .deep, minutes: night.deepMinutes, share: 0,
                                 delta: delta(minutes: night.deepMinutes, average: averages?.deep)),
                    BreakdownRow(stage: .core, minutes: night.coreMinutes, share: 0,
                                 delta: delta(minutes: night.coreMinutes, average: averages?.core)),
                    BreakdownRow(stage: .rem, minutes: night.remMinutes, share: 0,
                                 delta: delta(minutes: night.remMinutes, average: averages?.rem)),
                    BreakdownRow(stage: .awake, minutes: night.awakeMinutes, share: 0,
                                 delta: delta(minutes: night.awakeMinutes, average: averages?.awake))]
        if night.unspecifiedMinutes > 0 {
            rows.append(BreakdownRow(stage: .asleepUnspecified, minutes: night.unspecifiedMinutes, share: 0, delta: nil))
        }
        let total = Double(rows.reduce(0) { $0 + $1.minutes })
        return rows.map { row in
            var shared = row
            shared.share = total > 0 ? Double(row.minutes) / total : 0
            return shared
        }
    }

    // MARK: - Parlés

    /// « Endormi à 23 heures 10, réveillé à 6 heures 50, 1 réveil, 7 heures 30 minutes de sommeil, dont 1 heure 30 minutes de
    /// profond, 5 heures de léger, 1 heure de paradoxal ».
    static func spokenSummary(_ night: NightSleep, calendar: Calendar) -> String {
        let asleep = spokenClock(night.fellAsleep, calendar: calendar)
        let awake = spokenClock(night.wokeUp, calendar: calendar)
        let total = spokenMinutes(night.asleepMinutes)
        var text = String(localized: "Endormi à \(asleep), réveillé à \(awake), \(awakenings(night.awakenings)), \(total) de sommeil",
                          bundle: .module)
        guard night.hasStages else {
            return text + String(localized: ", phases non fournies par ta source", bundle: .module)
        }
        let stages = [(SleepStage.deep, night.deepMinutes), (.core, night.coreMinutes), (.rem, night.remMinutes),
                      (.asleepUnspecified, night.unspecifiedMinutes)]
            .filter { $0.1 > 0 }
            .map { stage, minutes in "\(spokenMinutes(minutes)) \(spokenStage(stage))" }
        if !stages.isEmpty {
            text += String(localized: ", dont \(stages.joined(separator: ", "))", bundle: .module)
        }
        return text
    }

    /// « Objectif 8 heures, 50 minutes de moins », « Objectif 8 heures atteint ».
    static func spokenGoalGap(asleepMinutes: Int, goalMinutes: Int) -> String {
        guard !SleepGoal.isIncompleteNight(asleepMinutes: asleepMinutes) else { return incompleteNight }
        let goal = spokenMinutes(goalMinutes)
        guard asleepMinutes < goalMinutes else { return String(localized: "Objectif \(goal) atteint", bundle: .module) }
        let missing = spokenMinutes(goalMinutes - asleepMinutes)
        return String(localized: "Objectif \(goal), \(missing) de moins", bundle: .module)
    }

    /// « Coucher régulier, à plus ou moins 25 minutes sur 14 nuits » ; sans écart, « à la même heure ».
    static func spokenRegularity(minutes: Int) -> String {
        let gap = spokenMinutes(minutes)
        let nights = BedtimeRegularity.windowNights
        guard minutes != 0 else { return String(localized: "Coucher régulier, à la même heure sur \(nights) nuits", bundle: .module) }
        switch BedtimeRegularity.level(minutes: minutes) {
        case .regular: return String(localized: "Coucher régulier, à plus ou moins \(gap) sur \(nights) nuits", bundle: .module)
        case .fairlyRegular:
            return String(localized: "Coucher assez régulier, à plus ou moins \(gap) sur \(nights) nuits", bundle: .module)
        case .irregular: return String(localized: "Coucher irrégulier, à plus ou moins \(gap) sur \(nights) nuits", bundle: .module)
        }
    }

    /// « La nuit du 19 au 20 novembre », pour les boutons ‹ ›.
    static func spokenTitle(_ night: NightSleep, calendar: Calendar) -> String {
        let evening = calendar.date(byAdding: .day, value: -1, to: night.day) ?? night.day
        let sameMonth = calendar.component(.month, from: evening) == calendar.component(.month, from: night.day)
        guard PulseLocale.isFrench() else {
            let end = sameMonth ? formatted(night.day, calendar: calendar, format: "d") : PulseSpoken.date(night.day, calendar: calendar)
            return String(localized: "La nuit du \(PulseSpoken.date(evening, calendar: calendar)) au \(end)", bundle: .module)
        }
        let start = sameMonth ? formatted(evening, calendar: calendar, format: "d") : PulseSpoken.date(evening, calendar: calendar)
        return String(localized: "La nuit du \(start) au \(PulseSpoken.date(night.day, calendar: calendar))", bundle: .module)
    }

    /// « de profond », « de léger », « de paradoxal », « sans phase ».
    private static func spokenStage(_ stage: SleepStage) -> String {
        switch stage {
        case .deep: String(localized: "de profond", bundle: .module)
        case .core: String(localized: "de léger", bundle: .module)
        case .rem: String(localized: "de paradoxal", bundle: .module)
        case .awake: String(localized: "d'éveil", bundle: .module)
        case .asleepUnspecified, .inBed: String(localized: "sans phase", bundle: .module)
        }
    }

    static func spokenMinutes(_ minutes: Int) -> String {
        PulseSpoken.duration(seconds: minutes * 60)
    }

    private static func spokenClock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return PulseSpoken.clock(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    private static func formatted(_ date: Date, calendar: Calendar, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = PulseLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
