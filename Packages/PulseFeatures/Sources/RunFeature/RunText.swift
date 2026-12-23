import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The texts of the run, shown and spoken. Spoken: units written out in full via `PulseSpoken`; on screen, values
/// via `PulseUnits` (kilometers or miles depending on the region). Pure functions, tested.
public enum RunText {
    private static let dash = "—"
    /// Mean radius of the Earth, in meters, for the route distance.
    private static let earthRadius = 6_371_000.0

    // MARK: Voice announcements

    /// What the run says out loud: « 3 kilomètres. 16 minutes 40. Allure 5 minutes 32 par kilomètre. », « Mi-objectif. »,
    /// « Objectif atteint. ». Passed as is to the service as `spokenText`. The passes stay those of the kilometers (the
    /// times per kilometer are saved with the route); in a miles region, the pace is said per mile.
    @Sendable public static func spokenText(for event: RunAnnouncementEvent) -> String {
        switch event {
        case let .kilometer(kilometer, movingSeconds, splitSeconds):
            let count = kilometres(kilometer)
            let time = PulseSpoken.duration(seconds: movingSeconds)
            let pace = PulseSpoken.pace(secondsPerKilometer: splitSeconds)
            return String(localized: "\(count). \(time). Allure \(pace).", bundle: .module)
        case .halfTarget:
            return String(localized: "Mi-objectif.", bundle: .module)
        case .targetReached:
            return String(localized: "Objectif atteint.", bundle: .module)
        case let .intervalBlock(block, repetitions, pace):
            let title = PulseIntervalText.titleSpoken(block, repetitions: repetitions)
            let length = PulseIntervalText.lengthSpoken(block.length)
            return effortPaceSpoken(pace) + String(localized: "\(title), \(length).", bundle: .module)
        case .intervalsFinished(let pace):
            return effortPaceSpoken(pace) + String(localized: "Fractionné terminé.", bundle: .module)
        case .pace(let alert):
            return paceAlertSpoken(alert)
        }
    }

    /// « Allure de l'effort : 3 minutes 45 par kilomètre. », said before the next block; empty without a pace.
    static func effortPaceSpoken(_ secondsPerKm: Int?) -> String {
        guard let secondsPerKm, secondsPerKm > 0 else { return "" }
        let pace = PulseSpoken.pace(secondsPerKilometer: secondsPerKm)
        return String(localized: "Allure de l'effort : \(pace). ", bundle: .module)
    }

    // MARK: Intervals

    /// « Fractionné · 10 min + 6 × 400 m, récup 1 min 30 + 10 min ».
    static func intervalsLine(_ launch: RunLaunch) -> String? {
        launch.intervals.map { String(localized: "\(launch.title) · \(PulseIntervalText.summary($0))", bundle: .module) }
    }

    /// « Fractionné, échauffement 10 minutes, 6 fois 400 mètres, … ».
    static func intervalsLineSpoken(_ launch: RunLaunch) -> String? {
        launch.intervals.map { "\(launch.title), \(PulseIntervalText.summarySpoken($0))" }
    }

    /// What is left of the current block: « 1:12 » for a timed block, « 120 m » for a distance block; `nil` for a distance
    /// block without a measured distance.
    static func intervalRemaining(_ progress: IntervalProgress, movingSeconds: Double) -> String? {
        if let seconds = progress.remainingSeconds(at: movingSeconds) { return elapsed(seconds: Int(seconds.rounded(.up))) }
        return progress.remainingMeters.map { String(localized: "\(Int($0.rounded())) m", bundle: .module) }
    }

    /// « reste 1 minute 12 », « reste 120 mètres ».
    static func intervalRemainingSpoken(_ progress: IntervalProgress, movingSeconds: Double) -> String? {
        if let seconds = progress.remainingSeconds(at: movingSeconds) {
            return String(localized: "reste \(PulseSpoken.duration(seconds: Int(seconds.rounded(.up))))", bundle: .module)
        }
        return progress.remainingMeters.map {
            String(localized: "reste \(PulseIntervalText.lengthSpoken(.meters(Int($0.rounded()))))", bundle: .module)
        }
    }

    /// The message of the « Bloc suivant » confirmation: « « Effort 3/8 » se termine maintenant. »
    static func intervalSkipMessage(_ title: String) -> String {
        String(localized: "« \(title) » se termine maintenant.", bundle: .module)
    }

    /// « Ensuite : Récupération, 1 min 30 ».
    static func intervalNext(_ block: IntervalBlock, repetitions: Int) -> String {
        let title = PulseIntervalText.title(block, repetitions: repetitions)
        return String(localized: "Ensuite : \(title), \(PulseIntervalText.length(block.length))", bundle: .module)
    }

    /// « Ensuite : Récupération, 1 minute 30 ».
    static func intervalNextSpoken(_ block: IntervalBlock, repetitions: Int) -> String {
        let title = PulseIntervalText.titleSpoken(block, repetitions: repetitions)
        return String(localized: "Ensuite : \(title), \(PulseIntervalText.lengthSpoken(block.length))", bundle: .module)
    }

    /// « Effort 3 », « 1'32" », « 3'50"/km »: an effort of the recap, its time and its pace.
    static func effortLine(_ effort: RunIntervalEffort) -> RunEffortLine {
        RunEffortLine(label: String(localized: "Effort \(effort.repetition)", bundle: .module), time: splitTime(effort.seconds),
                      pace: pace(effort.paceSecondsPerKm))
    }

    /// « Effort 3, 400 mètres en 1 minute 32 secondes, allure 3 minutes 50 par kilomètre ».
    static func effortSpoken(_ effort: RunIntervalEffort) -> String {
        let time = durationWithSeconds(Int(effort.seconds.rounded()))
        var text = String(localized: "Effort \(effort.repetition), \(time)", bundle: .module)
        if let meters = effort.distanceMeters {
            let distance = PulseIntervalText.lengthSpoken(.meters(Int(meters.rounded())))
            text = String(localized: "Effort \(effort.repetition), \(distance) en \(time)", bundle: .module)
        }
        guard let pace = effort.paceSecondsPerKm else { return text }
        return String(localized: "\(text), allure \(PulseSpoken.pace(secondsPerKilometer: pace))", bundle: .module)
    }

    /// « 1 kilomètre », « 3 kilomètres ».
    static func kilometres(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "kilomètre", bundle: .module),
                          plural: String(localized: "kilomètres", bundle: .module))
    }

    /// The km passed between two distances, for VoiceOver (low priority); `nil` without a pass or without a previous distance.
    static func kilometerPassed(from previous: Double?, to current: Double?) -> String? {
        guard let previous, let current else { return nil }
        let before = Int(previous / 1_000)
        let after = Int(current / 1_000)
        return after > before ? kilometres(after) : nil
    }

    // MARK: Screens

    /// « Localisation refusée : seul le temps est enregistré. »
    static var locationDenied: String {
        String(localized: "Localisation refusée : seul le temps est enregistré.", bundle: .module)
    }

    /// The approximate location does not measure distance: only time counts, and the setting that restores it.
    static var locationApproximate: String {
        // swiftlint:disable:next line_length
        String(localized: "Position précise désactivée : seul le temps est enregistré. Active « Position exacte » pour Pulse dans les réglages d'iOS pour mesurer la distance.",
               bundle: .module)
    }

    /// The GPS state when only the approximate location is allowed.
    static var approximateStatus: String {
        String(localized: "Position approximative", bundle: .module)
    }

    static var strengthSessionActive: String {
        String(localized: "Une séance de musculation est en cours.", bundle: .module)
    }

    /// « Recherche du signal », « Signal faible », « Prêt ».
    static func gpsStatus(_ quality: RunGPSQuality) -> String {
        switch quality {
        case .searching: String(localized: "Recherche du signal", bundle: .module)
        case .weak: String(localized: "Signal faible", bundle: .module)
        case .ready: String(localized: "Prêt", bundle: .module)
        }
    }

    /// « Footing facile · obj. 30 min », « Sortie longue · obj. 8,5 km », « Course libre »; for guided intervals, « Fractionné
    /// · 10 min + 6 × 400 m, récup 1 min 30 + 10 min ».
    static func goalLine(_ launch: RunLaunch) -> String {
        if let line = intervalsLine(launch) { return line }
        guard let goal = goal(launch) else { return launch.title }
        return String(localized: "\(launch.title) · obj. \(goal)", bundle: .module)
    }

    /// « 30 min », « 8,5 km », or the blocks of guided intervals; `nil` without a goal.
    static func goal(_ launch: RunLaunch) -> String? {
        if let intervals = launch.intervals { return PulseIntervalText.summary(intervals) }
        if let minutes = launch.targetMinutes, minutes > 0 { return PulseFormat.duration(minutes: minutes) }
        if let km = launch.targetKm, km > 0 {
            return PulseUnits.current.distance(kilometres: km, maxFractionDigits: 1)
        }
        return nil
    }

    /// « Objectif : 30 minutes », « Objectif : 8,5 kilomètres », or the blocks of guided intervals; `nil` without a goal.
    static func goalSpoken(_ launch: RunLaunch) -> String? {
        if let intervals = launch.intervals { return PulseIntervalText.summarySpoken(intervals) }
        if let minutes = launch.targetMinutes, minutes > 0 {
            return String(localized: "Objectif : \(PulseSpoken.duration(seconds: minutes * 60))", bundle: .module)
        }
        if let km = launch.targetKm, km > 0 {
            return String(localized: "Objectif : \(PulseSpoken.kilometres(km))", bundle: .module)
        }
        return nil
    }

    /// « 24:13 », « 1:02:05 ».
    static func elapsed(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        return hours > 0 ? "\(hours):\(padded(minutes)):\(padded(rest))" : "\(minutes):\(padded(rest))"
    }

    /// « 24 minutes 13 ».
    static func elapsedSpoken(seconds: Int) -> String {
        PulseSpoken.duration(seconds: seconds)
    }

    /// « 4,38 km »; « — » without distance.
    static func distance(_ meters: Double?) -> String {
        guard let meters, meters.isFinite else { return dash }
        return PulseUnits.current.distance(meters: meters, maxFractionDigits: 2)
    }

    /// « 4,99 km », « 5,00 km »: the distance of the run in progress, always with two decimals so the figure does not jump
    /// from one width to another while running; « — » without distance.
    static func liveDistance(_ meters: Double?) -> String {
        guard let meters, meters.isFinite else { return dash }
        let style = FloatingPointFormatStyle<Double>.number
            .locale(PulseLocale.current)
            .precision(.fractionLength(2))
            .grouping(.never)
        let units = PulseUnits.current
        return "\(units.displayedDistance(meters: max(0, meters)).formatted(style)) \(units.distanceSymbol)"
    }

    /// « 4,4 kilomètres »; `nil` without distance.
    static func distanceSpoken(_ meters: Double?) -> String? {
        guard let meters, meters.isFinite else { return nil }
        return PulseSpoken.kilometres(meters / 1_000)
    }

    /// « 5'31"/km »; « — » without pace.
    static func pace(_ secondsPerKm: Int?) -> String {
        guard let secondsPerKm, secondsPerKm > 0 else { return dash }
        let units = PulseUnits.current
        return "\(splitTime(Double(units.paceSeconds(secondsPerKilometer: Double(secondsPerKm)))))\(units.paceSuffix)"
    }

    /// « 5 minutes 31 par kilomètre »; « pas encore d'allure » without pace.
    static func paceSpoken(_ secondsPerKm: Int?) -> String {
        guard let secondsPerKm, secondsPerKm > 0 else { return String(localized: "pas encore d'allure", bundle: .module) }
        return PulseSpoken.pace(secondsPerKilometer: secondsPerKm)
    }

    /// « 5'32" »: minutes and seconds of a time per km; « 5:32 » in English.
    static func splitTime(_ seconds: Double) -> String {
        PulseUnits.current.paceClock(seconds: max(0, Int(seconds.rounded())))
    }

    /// « 81 % »; « 81% » in English.
    static func percent(_ progress: Double) -> String {
        PulseFormat.percent(PulseFormat.integer(min(max(progress, 0), 9.99) * 100, unit: nil))
    }

    /// « 152 bpm ».
    static func heartRate(_ bpm: Double) -> String {
        PulseFormat.integer(bpm, unit: "bpm")
    }

    /// « 152 battements par minute ».
    static func heartRateSpoken(_ bpm: Double) -> String {
        String(localized: "\(PulseFormat.integer(bpm, unit: nil)) battements par minute", bundle: .module)
    }

    // MARK: Recap

    /// « Kilomètre 3, 5 minutes 32 secondes »; the last one, partial: « Kilomètre 5 partiel, 420 mètres, 2 minutes 10 secondes ».
    static func splitSpoken(_ split: RunSplit) -> String {
        let time = durationWithSeconds(Int(split.seconds.rounded()))
        guard split.distanceMeters < 999.5 else {
            return String(localized: "Kilomètre \(split.kilometer), \(time)", bundle: .module)
        }
        let meters = PulseSpoken.count(Int(split.distanceMeters.rounded()), singular: String(localized: "mètre", bundle: .module),
                                       plural: String(localized: "mètres", bundle: .module))
        return String(localized: "Kilomètre \(split.kilometer) partiel, \(meters), \(time)", bundle: .module)
    }

    /// « Km 3 », or « 0,42 km » for the last partial kilometer. Times are taken at each kilometer, as saved
    /// with the route, even in a miles region: the partial kilometer is therefore always written in kilometers.
    static func splitLabel(_ split: RunSplit) -> String {
        guard split.distanceMeters < 999.5 else { return String(localized: "Km \(split.kilometer)", bundle: .module) }
        return PulseUnits(measurementSystem: .metric).distance(meters: split.distanceMeters, maxFractionDigits: 2)
    }

    /// « 5 minutes 32 secondes », « 1 heure 2 minutes 5 secondes »: the unit is said with each number.
    static func durationWithSeconds(_ seconds: Int) -> String {
        let total = max(0, seconds)
        var parts: [String] = []
        if total >= 3600 {
            parts.append(PulseSpoken.count(total / 3600, singular: String(localized: "heure", bundle: .module),
                                           plural: String(localized: "heures", bundle: .module)))
        }
        if total >= 60 {
            parts.append(PulseSpoken.count((total % 3600) / 60, singular: String(localized: "minute", bundle: .module),
                                           plural: String(localized: "minutes", bundle: .module)))
        }
        parts.append(PulseSpoken.count(total % 60, singular: String(localized: "seconde", bundle: .module),
                                       plural: String(localized: "secondes", bundle: .module)))
        return parts.joined(separator: " ")
    }

    /// « Tracé de la course, 4,4 kilomètres ».
    static func routeLabel(distanceMeters: Double) -> String {
        String(localized: "Tracé de la course, \(PulseSpoken.kilometres(distanceMeters / 1_000))", bundle: .module)
    }

    /// The length of the route, the sum of the segments between its points (haversine formula), in meters.
    static func routeDistance(_ points: [RunTrackPoint]) -> Double {
        zip(points, points.dropFirst()).reduce(0) { total, pair in
            let (from, to) = pair
            let lat1 = from.latitude * .pi / 180
            let lat2 = to.latitude * .pi / 180
            let deltaLat = lat2 - lat1
            let deltaLon = (to.longitude - from.longitude) * .pi / 180
            let haversine = sin(deltaLat / 2) * sin(deltaLat / 2) + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
            return total + 2 * earthRadius * asin(min(1, sqrt(haversine)))
        }
    }

    /// « +42 m » of positive elevation gain.
    static func elevation(_ meters: Double) -> String {
        "+\(PulseFormat.integer(meters, unit: "m"))"
    }

    /// « 42 mètres de dénivelé positif ».
    static func elevationSpoken(_ meters: Double) -> String {
        let count = PulseSpoken.count(Int(meters.rounded()), singular: String(localized: "mètre", bundle: .module),
                                      plural: String(localized: "mètres", bundle: .module))
        return String(localized: "\(count) de dénivelé positif", bundle: .module)
    }

    // MARK: Resume and forgotten runs

    /// « Course interrompue : enregistrer 4,2 km jusqu'à 7 h 52 ? »; without distance, « Course interrompue : l'enregistrer jusqu'à
    /// 7 h 05 ? ».
    public static func recoveryMessage(_ offer: RunRecoveryOffer, calendar: Calendar) -> String {
        let time = clock(offer.lastPointAt, calendar: calendar)
        guard let meters = offer.distanceMeters else {
            return String(localized: "Course interrompue : l'enregistrer jusqu'à \(time) ?", bundle: .module)
        }
        let distance = PulseUnits.current.distance(meters: meters, maxFractionDigits: 1)
        return String(localized: "Course interrompue : enregistrer \(distance) jusqu'à \(time) ?", bundle: .module)
    }

    /// « Course toujours en cours ? Pulse peut la terminer à 7 h 52, ton dernier déplacement. »
    public static func forgottenMessage(_ end: Date, calendar: Calendar) -> String {
        let time = clock(end, calendar: calendar)
        return String(localized: "Course toujours en cours ? Pulse peut la terminer à \(time), ton dernier déplacement.",
                      bundle: .module)
    }

    /// « 7 h 52 », « 7 h 05 »: also the button « Terminer à … » of the forgotten-run alert, in the app.
    public static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(localized: "\(parts.hour ?? 0) h \(padded(parts.minute ?? 0))", bundle: .module)
    }

    private static func padded(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}

/// An effort line of the recap: its name, its time and its pace, already formatted.
struct RunEffortLine: Equatable {
    var label: String
    var time: String
    var pace: String
}
