import Foundation
import PulseDesignSystem
import PulseDomain

/// Les textes et états que les widgets Série, Semaine, Prochaine séance et Charge tirent de l'instantané (spec M6 §11).
enum WidgetPlanningText {
    /// L'instantané du jour avec sa série et sa semaine.
    struct Planning {
        var snapshot: WidgetSnapshot
        var streak: WidgetStreak
        var week: [WidgetDay]
    }

    /// L'instantané de `date`, quand il porte la semaine et la série.
    static func planning(_ snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar) -> Planning? {
        guard let snapshot, calendar.isDate(snapshot.day, inSameDayAs: date), let streak = snapshot.streak,
              let week = snapshot.week, week.count == 7 else { return nil }
        return Planning(snapshot: snapshot, streak: streak, week: week)
    }

    /// Un jour fait est plein, aujourd'hui marqué, un jour prévu creux. Un jour manqué se montre comme un repos : le widget
    /// ne fait pas de reproche.
    static func state(of day: WidgetDay) -> StreakWidgetContent.DayState {
        switch day.state {
        case .done: .completed
        case _ where day.isToday: .today
        case .planned: .upcoming
        case .missed, .rest: .rest
        }
    }

    /// « L », « M », « M », « J », « V », « S », « D » en français, « M », « T », « W », « T », « F », « S », « S » en anglais :
    /// l'initiale du jour dans la langue de l'app, comme les boutons des jours (#266).
    /// « Ouvre Pulse pour la mettre à jour »: the one hint every widget shows before its first snapshot.
    public static var openToUpdate: String {
        String(localized: "Ouvre Pulse pour la mettre à jour", bundle: .module)
    }

    static func letter(of day: WidgetDay, calendar: Calendar) -> String {
        let weekdays: [Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let index = (calendar.component(.weekday, from: day.date) - 1) % 7
        return weekdays[index].localizedInitial()
    }

    static func icon(of kind: WidgetDayKind) -> String {
        switch kind {
        case .strength: "dumbbell.fill"
        case .run: "figure.run"
        case .rest: "minus"
        }
    }

    /// « 1,12 ».
    static func ratio(_ value: Double) -> String {
        PulseFormat.decimal(value, maxFractionDigits: 2)
    }

    /// La zone du ratio, son texte et sa couleur.
    static func zone(of ratio: Double) -> WidgetLoadZone {
        WidgetLoadZone(ratio: ratio)
    }

    /// « Demain », « Jeudi ».
    static func timing(of date: Date, from now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "Demain", bundle: .module)
        }
        let formatter = DateFormatter()
        formatter.locale = PulseLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date).capitalized(with: PulseLocale.current)
    }

    // MARK: - Textes lus par VoiceOver

    /// « Lundi fait, mardi repos, aujourd'hui mercredi, à venir, jeudi à venir » : l'état des 7 pastilles, jour par jour. Aujourd'hui
    /// se dit toujours « aujourd'hui », quel que soit son état. Un jour manqué se dit « repos », comme il se voit : pas de reproche.
    static func spokenWeek(_ week: [WidgetDay], calendar: Calendar) -> String {
        let parts = week.map { day -> String in
            let name = PulseSpoken.weekday(day.date, calendar: calendar)
            let status = switch day.state {
            case .done: String(localized: "fait", bundle: .module)
            case .planned: String(localized: "à venir", bundle: .module)
            case .missed, .rest: String(localized: "repos", bundle: .module)
            }
            return day.isToday ? String(localized: "aujourd'hui \(name), \(status)", bundle: .module)
                : String(localized: "\(name) \(status)", bundle: .module)
        }
        let sentence = parts.joined(separator: ", ")
        return sentence.prefix(1).uppercased() + sentence.dropFirst()
    }

    /// La semaine de l'exemple : trois jours faits, un repos, aujourd'hui vendredi prévu, une course samedi, un repos dimanche.
    static func sampleWeek(containing date: Date, calendar: Calendar) -> [WidgetDay] {
        let layout: [(WidgetDayKind, WidgetDayState)] = [(.strength, .done), (.run, .done), (.strength, .done), (.rest, .rest),
                                                         (.strength, .planned), (.run, .planned), (.rest, .rest)]
        return zip(weekDates(containing: date, calendar: calendar), layout).enumerated().map { index, entry in
            WidgetDay(date: entry.0, kind: entry.1.0, state: entry.1.1, isToday: index == 4)
        }
    }

    /// Les 7 jours de la semaine (du lundi au dimanche) de `date`, pour l'exemple sans instantané.
    static func weekDates(containing date: Date, calendar: Calendar) -> [Date] {
        let start = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: start) + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offset, to: start) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
    }

    /// « 5 minutes 45 à 6 minutes 5 par kilomètre » : la fourchette d'allure, en secondes par kilomètre ; « par mile » dans une
    /// région en miles.
    static func spokenPace(fastest: Int, slowest: Int, units: PulseUnits = .current) -> String {
        let from = PulseSpoken.duration(seconds: units.paceSeconds(secondsPerKilometer: Double(fastest)))
        let to = PulseSpoken.duration(seconds: units.paceSeconds(secondsPerKilometer: Double(slowest)))
        return units.distanceUnit == .km ? String(localized: "\(from) à \(to) par kilomètre", bundle: .module)
            : String(localized: "\(from) à \(to) par mile", bundle: .module)
    }

    /// « 5:45 à 6:05 /km » : la fourchette d'allure affichée, en secondes par kilomètre ; « /mi » dans une région en miles.
    static func paceRange(fastest: Int, slowest: Int, units: PulseUnits = .current) -> String {
        func clock(_ secondsPerKilometer: Int) -> String {
            let seconds = units.paceSeconds(secondsPerKilometer: Double(secondsPerKilometer))
            return "\(seconds / 60):\(seconds % 60 < 10 ? "0" : "")\(seconds % 60)"
        }
        return String(localized: "\(clock(fastest)) à \(clock(slowest)) \(units.paceSuffix)", bundle: .module)
    }

    /// Le détail d'une séance dit en toutes lettres : « Sortie facile · 45 min » donne « Sortie facile, 45 minutes », « 12,5 km »
    /// donne « 12,5 kilomètres » et « 7,8 mi » « 7,8 miles ». L'unité dite est celle du texte, écrit par l'app.
    static func spokenDetail(_ detail: String) -> String {
        var spoken = detail.replacing(" · ", with: ", ")
        spoken = spoken.replacing(/(\d+) min\b/) { match in
            PulseSpoken.duration(seconds: (Int(match.1) ?? 0) * 60)
        }
        let metric = PulseUnits(measurementSystem: .metric)
        spoken = spoken.replacing(/(\d+(?:[.,]\d+)?) km\b/) { match in
            PulseSpoken.kilometres(Double(match.1.replacing(",", with: ".")) ?? 0, units: metric)
        }
        let imperial = PulseUnits(measurementSystem: .us)
        spoken = spoken.replacing(/(\d+(?:[.,]\d+)?) mi\b/) { match in
            PulseSpoken.kilometres(imperial.kilometres(displayed: Double(match.1.replacing(",", with: ".")) ?? 0), units: imperial)
        }
        return spoken
    }
}
