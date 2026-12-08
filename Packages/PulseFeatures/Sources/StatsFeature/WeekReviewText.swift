import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Les textes du bilan de la semaine : le titre de la semaine, la phrase d'ouverture selon le ton (jamais un constat d'échec),
/// chaque ligne de la carte et sa forme dite par VoiceOver.
enum WeekReviewText {
    static var eyebrow: String { String(localized: "Bilan de la semaine", bundle: .module) }

    /// « Du 16 novembre au 22 novembre » : du lundi au dimanche.
    static func title(weekStart: Date, calendar: Calendar) -> String {
        let sunday = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let start = StatsText.dayMonth(weekStart, calendar: calendar)
        let end = StatsText.dayMonth(sunday, calendar: calendar)
        return String(localized: "Du \(start) au \(end)", bundle: .module)
    }

    /// La phrase d'ouverture : douce pour une semaine calme, sans compter ce qui manque.
    static func headline(_ review: WeekReview) -> String {
        switch review.tone {
        case .quiet where review.sessionsDone == 0: String(localized: "Une semaine au calme", bundle: .module)
        case .quiet: String(localized: "Une semaine plus légère", bundle: .module)
        case .steady: String(localized: "Une semaine active", bundle: .module)
        case .complete: String(localized: "Semaine complète", bundle: .module)
        }
    }

    /// La phrase sous le titre.
    static func detail(_ review: WeekReview) -> String {
        let done = review.sessionsDone
        let planned = review.sessionsPlanned
        switch review.tone {
        case .quiet:
            return done == 0
                ? String(localized: "Repos, vacances ou imprévu : ça fait partie du chemin. Ta prochaine séance t'attend quand tu veux.",
                         bundle: .module)
                : String(localized: "Une séance cette semaine, c'est toujours ça de gagné. Tu reprends le rythme à ton allure.",
                         bundle: .module)
        case .steady:
            let sessions = StatsText.sessionCount(done)
            return planned > 0
                ? String(localized: "\(sessions) sur \(planned) prévues. Chaque séance compte.", bundle: .module)
                : String(localized: "\(sessions) cette semaine. Chaque séance compte.", bundle: .module)
        case .complete:
            return String(localized: "Toutes tes séances prévues sont faites. Bien joué.", bundle: .module)
        }
    }

    // MARK: - Séances

    static var strengthTitle: String { String(localized: "Musculation", bundle: .module) }
    static var runTitle: String { String(localized: "Course", bundle: .module) }

    /// « 3 / 4 », ou « 2 » sans séance prévue.
    static func tally(_ tally: WeekReviewTally) -> String {
        tally.planned > 0 ? "\(tally.done) / \(tally.planned)" : "\(tally.done)"
    }

    /// « 3 sur 4 prévues », « 2 séances ».
    static func tallySpoken(_ tally: WeekReviewTally) -> String {
        tally.planned > 0
            ? String(localized: "\(tally.done) sur \(tally.planned) prévues", bundle: .module)
            : StatsText.sessionCount(tally.done)
    }

    // MARK: - Volume

    static var volumeTitle: String { String(localized: "Volume", bundle: .module) }

    /// « 76 séries · 12 450 kg ».
    static func volume(sets: Int, tonnageKg: Double) -> String {
        var parts = [StatsText.setCount(sets)]
        if tonnageKg > 0 { parts.append(PulseUnits.current.weight(tonnageKg, maxFractionDigits: 0, grouped: true)) }
        return parts.joined(separator: " · ")
    }

    /// « 76 séries, 12 450 kilos ».
    static func volumeSpoken(sets: Int, tonnageKg: Double) -> String {
        var parts = [StatsText.setCount(sets)]
        if tonnageKg > 0 { parts.append(PulseSpoken.kilos(tonnageKg.rounded())) }
        return parts.joined(separator: ", ")
    }

    /// « Jambes 24 séries », un groupe par ligne.
    static func group(_ group: WeekReviewGroup) -> String {
        "\(group.group.localizedName) \(StatsText.setsText(group.sets))"
    }

    // MARK: - Course

    static var distanceTitle: String { String(localized: "Distance courue", bundle: .module) }

    // MARK: - Sommeil et score

    static var sleepTitle: String { String(localized: "Sommeil moyen", bundle: .module) }

    /// « Objectif 8 h ».
    static func sleepGoal(_ minutes: Int) -> String {
        String(localized: "Objectif \(PulseFormat.duration(minutes: minutes))", bundle: .module)
    }

    /// « Objectif 8 heures ».
    static func sleepGoalSpoken(_ minutes: Int) -> String {
        String(localized: "Objectif \(StatsText.durationSpoken(minutes: Double(minutes)))", bundle: .module)
    }

    /// « 48 min sous ton objectif », « 12 min au-dessus de ton objectif », « Pile ton objectif ».
    static func sleepGap(average: Double, goal: Int) -> String {
        let gap = Int(average.rounded()) - goal
        if abs(gap) < 5 { return String(localized: "Pile ton objectif", bundle: .module) }
        let amount = PulseFormat.duration(minutes: abs(gap))
        return gap < 0
            ? String(localized: "\(amount) sous ton objectif", bundle: .module)
            : String(localized: "\(amount) au-dessus de ton objectif", bundle: .module)
    }

    static func sleepGapSpoken(average: Double, goal: Int) -> String {
        let gap = Int(average.rounded()) - goal
        if abs(gap) < 5 { return String(localized: "Pile ton objectif", bundle: .module) }
        let amount = StatsText.durationSpoken(minutes: Double(abs(gap)))
        return gap < 0
            ? String(localized: "\(amount) sous ton objectif", bundle: .module)
            : String(localized: "\(amount) au-dessus de ton objectif", bundle: .module)
    }

    static var noSleep: String { String(localized: "Aucune nuit mesurée cette semaine.", bundle: .module) }

    static var scoreTitle: String { String(localized: "Score moyen", bundle: .module) }

    /// « +4 vs semaine préc. », « −3 vs semaine préc. » ; « Pas de score la semaine d'avant ».
    static func scoreChange(_ change: Double?) -> String {
        guard let change else { return String(localized: "Pas de score la semaine d'avant", bundle: .module) }
        let points = PulseFormat.signedInteger(change, unit: "").trimmingCharacters(in: .whitespaces)
        return String(localized: "\(points) vs semaine préc.", bundle: .module)
    }

    /// « 4 points de plus que la semaine précédente ».
    static func scoreChangeSpoken(_ change: Double?) -> String {
        guard let change else { return String(localized: "Pas de score la semaine d'avant", bundle: .module) }
        let points = Int(abs(change).rounded())
        if points == 0 { return String(localized: "Comme la semaine précédente", bundle: .module) }
        return change > 0
            ? String(localized: "\(points) points de plus que la semaine précédente", bundle: .module)
            : String(localized: "\(points) points de moins que la semaine précédente", bundle: .module)
    }

    static var noScore: String { String(localized: "Pas de score cette semaine.", bundle: .module) }

    // MARK: - Records

    static var recordsTitle: String { String(localized: "Records", bundle: .module) }

    /// « 1 record », « 5 records ».
    static func recordCount(_ count: Int) -> String {
        count == 1 ? String(localized: "1 record", bundle: .module) : String(localized: "\(count) records", bundle: .module)
    }

    /// Les noms des exercices et des distances, sans doublon, trois au plus : « Squat, Développé couché, 5 km ».
    static func recordNames(_ review: WeekReview, limit: Int = 3) -> [String] {
        var seen = Set<String>()
        let strength = review.records.map(\.name).filter { seen.insert($0).inserted }
        let runs = review.runRecords.map { RecordShareCard.title($0.distance) }
        return Array((strength + runs).prefix(limit))
    }

    // MARK: - Semaine suivante

    static var nextWeekTitle: String { String(localized: "Semaine suivante", bundle: .module) }
    static var nothingPlanned: String { String(localized: "Aucune séance prévue pour l'instant.", bundle: .module) }

    /// « lun. », le jour de la semaine en court.
    static func weekday(_ date: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    static func deload(_ deload: WeekReviewDeload, calendar: Calendar) -> String {
        switch deload {
        case .planned(let until):
            let sunday = calendar.date(byAdding: .day, value: -1, to: until) ?? until
            let day = StatsText.dayMonth(sunday, calendar: calendar)
            return String(localized: "Semaine de décharge : séances allégées jusqu'au \(day).", bundle: .module)
        case .proposed:
            return String(localized: "Ta charge est élevée : une semaine de décharge t'est proposée sur l'accueil.", bundle: .module)
        }
    }

    // MARK: - Liste

    /// La ligne d'un bilan passé : « 5 séances · 12 450 kg · 8,0 km », ou « Semaine calme ».
    static func summary(_ review: WeekReview) -> String {
        guard review.tone != .quiet || review.sessionsDone > 0 else { return String(localized: "Semaine calme", bundle: .module) }
        var parts = [StatsText.sessionCount(review.sessionsDone)]
        if review.tonnageKg > 0 { parts.append(PulseUnits.current.weight(review.tonnageKg, maxFractionDigits: 0, grouped: true)) }
        if review.runMeters > 0 { parts.append(StatsText.kilometers(meters: review.runMeters)) }
        if review.totalRecords > 0 { parts.append(recordCount(review.totalRecords)) }
        return parts.joined(separator: " · ")
    }

    static var inProgress: String { String(localized: "En cours", bundle: .module) }
}
