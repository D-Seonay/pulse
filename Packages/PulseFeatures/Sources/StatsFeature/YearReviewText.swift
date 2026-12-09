import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Les textes du bilan de l'année (« Ton année avec Pulse ») : les chiffres mis en forme, les phrases des pages et ce que
/// VoiceOver lit de chacune. Le tutoiement, sans point d'exclamation ni promesse de santé.
enum YearReviewText {
    // MARK: Période

    /// « 2026 », sans séparateur de milliers.
    static func year(_ year: Int) -> String { String(year) }

    /// « Ton année 2026 » : le titre de la carte de Stats et de la ligne du Profil.
    static func title(year: Int) -> String {
        String(localized: "Ton année \(self.year(year))", bundle: .module)
    }

    /// « depuis le 24 novembre » quand la première séance tombe dans l'année, « toute l'année » une fois l'année finie,
    /// « depuis le début de l'année » sinon. En minuscule : il suit le nombre de séances.
    static func period(start: Date, startsMidYear: Bool, isComplete: Bool, calendar: Calendar) -> String {
        if startsMidYear {
            let day = StatsText.dayMonth(start, calendar: calendar)
            return String(localized: "depuis le \(day)", bundle: .module)
        }
        return isComplete ? String(localized: "toute l'année", bundle: .module)
            : String(localized: "depuis le début de l'année", bundle: .module)
    }

    static func period(_ review: YearReview, calendar: Calendar) -> String {
        period(start: review.start, startsMidYear: review.startsMidYear, isComplete: review.isComplete, calendar: calendar)
    }

    /// La période en début de ligne : « Depuis le 24 novembre ».
    static func capitalizedPeriod(_ review: YearReview, calendar: Calendar) -> String {
        capitalized(period(review, calendar: calendar))
    }

    /// « 142 séances · depuis le début de l'année » : la ligne de la carte de Stats et du Profil.
    static func teaser(_ summary: YearReviewSummary, calendar: Calendar) -> String {
        let period = period(start: summary.start, startsMidYear: summary.startsMidYear, isComplete: summary.isComplete,
                            calendar: calendar)
        return "\(sessions(summary.sessions)) · \(period)"
    }

    static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased(with: PulseLocale.current) + text.dropFirst()
    }

    // MARK: Chiffres

    /// « 142 séances », « 1 séance ».
    static func sessions(_ count: Int) -> String {
        count == 1 ? String(localized: "1 séance", bundle: .module) : String(localized: "\(count) séances", bundle: .module)
    }

    /// Le nombre seul et son mot : « 142 » et « séances ».
    static func sessionsWord(_ count: Int) -> String {
        count == 1 ? String(localized: "séance", bundle: .module) : String(localized: "séances", bundle: .module)
    }

    /// « 118 h » au-delà de 10 heures, à l'heure près ; « 7 h 40 » ou « 45 min » en dessous.
    static func hours(minutes: Double) -> String {
        guard minutes.isFinite, minutes >= 0 else { return StatsText.dash }
        guard minutes >= 600 else { return StatsText.duration(minutes: minutes) }
        return PulseFormat.duration(minutes: Int((minutes / 60).rounded()) * 60)
    }

    /// « 412,3 t » en kilos à partir d'une tonne, « 850 kg » en dessous ; « 909 000 lb » en livres.
    static func tonnage(kilograms: Double) -> String {
        let units = PulseUnits.current
        guard units.weightUnit == .kg else { return units.weight(kilograms, maxFractionDigits: 0, grouped: true) }
        guard kilograms >= 1_000 else { return units.weight(kilograms, maxFractionDigits: 0, grouped: true) }
        let tonnes = kilograms / 1_000
        let number = PulseFormat.grouped(tonnes, maxFractionDigits: tonnes >= 100 ? 0 : 1)
        return String(localized: "\(number) t", bundle: .module, comment: "Tonnes : le tonnage d'une année")
    }

    /// « 640 km » au-delà de 100 km, « 48,2 km » en dessous ; en miles selon le réglage.
    static func distance(meters: Double) -> String {
        PulseUnits.current.distance(meters: meters, maxFractionDigits: meters >= 100_000 ? 0 : 1, grouped: true)
    }

    /// « 12 semaines », « 1 semaine ».
    static func weeks(_ count: Int) -> String {
        count < 2 ? String(localized: "\(count) semaine", bundle: .module) : String(localized: "\(count) semaines", bundle: .module)
    }

    /// « mars », le mois en toutes lettres et en minuscule (« March » en anglais), dans le fuseau du calendrier.
    static func month(_ date: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.month(.wide)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// « janv. », « déc. » : le repère de mois sous la grille.
    static func shortMonth(_ date: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// En dessous de ce nombre de semaines, la grille ne porte que ses deux bouts : des repères de trimestre s'y
    /// chevaucheraient.
    static let quarterMarksMinimumWeeks = 20

    /// Les repères de trimestre sous la grille : pour chaque 1er janvier, avril, juillet et octobre que la grille contient, la
    /// colonne de sa semaine et le mois en court. Un mois à venir est écrit aussi : la grille montre déjà ses jours, à peine.
    /// Le 1er janvier suivant, dans la dernière colonne, n'est pas de l'année : il n'est pas écrit.
    static func quarterMarks(_ weeks: [[YearDay]], year: Int, calendar: Calendar) -> [(column: Int, label: String)] {
        weeks.enumerated().compactMap { column, week in
            week.first { day in
                calendar.component(.year, from: day.date) == year && calendar.component(.day, from: day.date) == 1
                    && [1, 4, 7, 10].contains(calendar.component(.month, from: day.date))
            }
            .map { (column: column, label: shortMonth($0.date, calendar: calendar)) }
        }
    }

    /// « 16 jours d'entraînement », « 1 jour d'entraînement ».
    static func trainedDays(_ count: Int) -> String {
        count == 1 ? String(localized: "1 jour d'entraînement", bundle: .module)
            : String(localized: "\(count) jours d'entraînement", bundle: .module)
    }

    /// « du 2 mars au 24 mai » : du lundi de la première semaine de la série au dimanche de la dernière, sans sortir de la
    /// période couverte (une série qui commence la semaine de la première séance part du jour de cette séance).
    static func streakRange(_ streak: BestStreak, review: YearReview, calendar: Calendar) -> String {
        let end = review.end
        let sunday = calendar.date(byAdding: .day, value: 6, to: streak.lastWeek) ?? streak.lastWeek
        let first = StatsText.dayMonth(max(streak.firstWeek, review.start), calendar: calendar)
        let last = StatsText.dayMonth(min(sunday, end), calendar: calendar)
        return String(localized: "du \(first) au \(last)", bundle: .module)
    }

    /// « 100 → 117,5 kg ».
    static func gainRange(_ gain: YearRecordGain) -> String {
        let units = PulseUnits.current
        let from = units.weightNumber(gain.fromKg, maxFractionDigits: 1, grouped: true)
        let to = units.weightNumber(gain.toKg, maxFractionDigits: 1, grouped: true)
        return "\(from) → \(to) \(units.weightSymbol)"
    }

    /// « +17,5 kg ».
    static func gainDelta(_ gain: YearRecordGain) -> String {
        "+" + PulseUnits.current.weight(gain.gainKg, maxFractionDigits: 1, grouped: true)
    }

    /// « 412 séries » : les séries pondérées de l'année, arrondies à l'unité.
    static func sets(_ sets: Double) -> String {
        StatsText.setsText(sets.rounded())
    }

    /// « 62 → 58 », d'une mesure arrondie à l'unité.
    static func change(_ change: YearBodyChange) -> String {
        "\(PulseFormat.integer(change.first, unit: nil)) → \(PulseFormat.integer(change.last, unit: nil))"
    }

    /// « février → novembre ».
    static func months(_ change: YearBodyChange, calendar: Calendar) -> String {
        "\(month(change.firstMonth, calendar: calendar)) → \(month(change.lastMonth, calendar: calendar))"
    }

    /// « 38 → 34 » et « ans » ; « 22 ans → 20 ans ou moins » d'un bloc quand une borne est touchée.
    static func fitnessAge(_ change: YearFitnessAgeChange) -> (number: String, unit: String) {
        guard change.then.bound == nil, change.now.bound == nil else {
            return ("\(FitnessAgeText.age(change.then)) → \(FitnessAgeText.age(change.now))", "")
        }
        let parts = FitnessAgeText.ageParts(change.now)
        return ("\(change.then.years) → \(parts.number)", parts.unit)
    }

    /// La règle de compte des séries, sous les muscles.
    static var setsNote: String {
        String(localized: "En séries de travail : une série compte entière pour le muscle principal, à moitié pour les autres.",
               bundle: .module)
    }

    /// « 1RM estimé ».
    static var estimatedOneRepMax: String { String(localized: "1RM estimé", bundle: .module) }

    /// « FC repos », « VFC », « Âge de forme » : les noms des lignes de la page Corps.
    static var restingHeartRate: String { String(localized: "FC repos", bundle: .module) }
    static var hrv: String { String(localized: "VFC", bundle: .module) }
    static var fitnessAgeName: String { String(localized: "Âge de forme", bundle: .module) }

    /// Le nom d'une page, en étiquette mono.
    static func eyebrow(_ page: YearReviewPage, year: Int) -> String {
        switch page {
        case .intro: String(localized: "Ton année avec Pulse", bundle: .module)
        case .volume: String(localized: "Volume", bundle: .module)
        case .regularity: String(localized: "Régularité", bundle: .module)
        case .records: String(localized: "Records", bundle: .module)
        case .muscles: String(localized: "Muscles", bundle: .module)
        case .body: String(localized: "Corps", bundle: .module)
        case .closing: title(year: year)
        }
    }

    /// « 3 sur 7 » : la position de la page, pour VoiceOver.
    static func position(_ index: Int, of count: Int) -> String {
        String(localized: "Page \(index + 1) sur \(count)", bundle: .module)
    }
}
