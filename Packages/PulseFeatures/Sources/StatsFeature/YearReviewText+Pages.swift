import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

extension YearReviewText {
    // MARK: VoiceOver

    /// Ce que VoiceOver lit d'une page : un seul élément, ses chiffres compris.
    static func spoken(_ page: YearReviewPage, review: YearReview, calendar: Calendar) -> String {
        let year = year(review.year)
        switch page {
        case .intro:
            return String(localized: """
                Ton année \(year) avec Pulse. \(capitalizedPeriod(review, calendar: calendar)) : \(sessions(review.sessions)), \
                \(hours(minutes: review.minutes)) d'entraînement.
                """, bundle: .module)
        case .volume:
            return ([String(localized: "Volume de l'année.", bundle: .module)] + volumeLines(review).map { "\($0.value) \($0.label)." })
                .joined(separator: " ")
        case .regularity:
            return regularitySpoken(review, calendar: calendar)
        case .records:
            return recordsSpoken(review)
        case .muscles:
            let lines = review.muscles.map { "\($0.muscle.localizedName), \(sets($0.sets))" }.joined(separator: " ; ")
            return String(localized: "Tes muscles les plus travaillés : \(lines).", bundle: .module)
        case .body:
            return bodySpoken(review, calendar: calendar)
        case .closing:
            return String(localized: "Ton année \(year) en un coup d'œil.", bundle: .module) + " "
                + closingMetrics(review).map { "\($0.value) \($0.label)." }.joined(separator: " ")
        }
    }

    private static func regularitySpoken(_ review: YearReview, calendar: Calendar) -> String {
        var parts = [String(localized: "Régularité.", bundle: .module)]
        let regularity = review.regularity
        if let streak = regularity.bestStreak {
            let range = streakRange(streak, review: review, calendar: calendar)
            parts.append(String(localized: "Ta meilleure série : \(weeks(streak.weeks)) d'affilée, \(range).", bundle: .module))
        }
        if let month = regularity.bestMonth {
            let name = self.month(month.month, calendar: calendar)
            parts.append(String(localized: "Ton mois le plus régulier : \(name), \(trainedDays(month.trainedDays)).", bundle: .module))
        }
        parts.append(String(localized: "\(trainedDays(regularity.trainedDays)) sur l'année.", bundle: .module))
        return parts.joined(separator: " ")
    }

    private static func recordsSpoken(_ review: YearReview) -> String {
        guard let records = review.records else { return "" }
        var parts = [recordsBeaten(records.beaten) + "."]
        if !records.gains.isEmpty {
            let gains = records.gains.map { "\($0.name), \(gainRange($0)), \(gainDelta($0))" }.joined(separator: " ; ")
            parts.append(String(localized: "Tes plus grands progrès en 1RM estimé : \(gains).", bundle: .module))
        }
        return parts.joined(separator: " ")
    }

    private static func bodySpoken(_ review: YearReview, calendar: Calendar) -> String {
        var parts = [String(localized: "Corps.", bundle: .module)]
        for line in bodyLines(review, calendar: calendar) {
            parts.append("\(line.name) : \(line.value), \(line.detail).")
        }
        return parts.joined(separator: " ")
    }

    // MARK: Lignes des pages

    /// Une ligne chiffrée : la valeur (« 412,3 t ») et ce qu'elle compte (« soulevées »).
    struct Line: Equatable {
        var value: String
        var label: String
    }

    /// Les volumes non nuls : tonnage, course, vélo.
    static func volumeLines(_ review: YearReview) -> [Line] {
        guard let volume = review.volume else { return [] }
        var lines: [Line] = []
        if volume.tonnageKg > 0 {
            // « 412,3 t soulevées », « 850 kg soulevés » : l'accord suit l'unité.
            let inTonnes = PulseUnits.current.weightUnit == .kg && volume.tonnageKg >= 1_000
            let label = inTonnes ? String(localized: "soulevées", bundle: .module, comment: "Des tonnes soulevées")
                : String(localized: "soulevés", bundle: .module, comment: "Des kilos ou des livres soulevés")
            lines.append(Line(value: tonnage(kilograms: volume.tonnageKg), label: label))
        }
        if volume.runMeters > 0 {
            lines.append(Line(value: distance(meters: volume.runMeters), label: String(localized: "en courant", bundle: .module)))
        }
        if volume.rideMeters > 0 {
            lines.append(Line(value: distance(meters: volume.rideMeters), label: String(localized: "à vélo", bundle: .module)))
        }
        return lines
    }

    /// « 23 records battus », « 1 record battu ».
    static func recordsBeaten(_ count: Int) -> String {
        count == 1 ? String(localized: "1 record battu", bundle: .module) : String(localized: "\(count) records battus", bundle: .module)
    }

    /// « records battus » ou « record battu », sans le nombre.
    static func recordsBeatenWord(_ count: Int) -> String {
        count == 1 ? String(localized: "record battu", bundle: .module) : String(localized: "records battus", bundle: .module)
    }

    /// Une ligne de la page Corps : le nom, la valeur d'un bout à l'autre et les deux mois (ou la phrase de l'âge de forme).
    struct BodyLine: Equatable {
        var name: String
        var value: String
        var unit: String
        var detail: String
    }

    static func bodyLines(_ review: YearReview, calendar: Calendar) -> [BodyLine] {
        guard let body = review.body else { return [] }
        var lines: [BodyLine] = []
        if let resting = body.restingHeartRate {
            lines.append(BodyLine(name: restingHeartRate, value: change(resting), unit: "bpm", detail: months(resting, calendar: calendar)))
        }
        if let hrv = body.hrv {
            lines.append(BodyLine(name: Self.hrv, value: change(hrv), unit: "ms", detail: months(hrv, calendar: calendar)))
        }
        if let age = body.fitnessAge {
            let value = fitnessAge(age)
            lines.append(BodyLine(name: fitnessAgeName, value: value.number, unit: value.unit,
                                  detail: String(localized: "d'après ta VO2 max", bundle: .module)))
        }
        return lines
    }

    /// Les chiffres de la page de fin : séances, heures, records battus, meilleure série.
    static func closingMetrics(_ review: YearReview) -> [Line] {
        var lines = [Line(value: "\(review.sessions)", label: sessionsWord(review.sessions)),
                     Line(value: hours(minutes: review.minutes), label: String(localized: "d'entraînement", bundle: .module))]
        if let records = review.records {
            lines.append(Line(value: "\(records.beaten)", label: recordsBeatenWord(records.beaten)))
        }
        if let streak = review.regularity.bestStreak {
            lines.append(Line(value: weeks(streak.weeks), label: String(localized: "meilleure série", bundle: .module)))
        } else {
            lines.append(Line(value: "\(review.regularity.trainedDays)", label: String(localized: "jours entraînés", bundle: .module)))
        }
        return lines
    }

    /// Les colonnes de la grille qui font la meilleure série, à mettre à la couleur du signal.
    static func streakColumns(_ regularity: YearRegularity) -> Set<Int> {
        guard let streak = regularity.bestStreak else { return [] }
        return Set(regularity.weeks.indices.filter { index in
            guard let monday = regularity.weeks[index].first?.date else { return false }
            return monday >= streak.firstWeek && monday <= streak.lastWeek
        })
    }

    /// Les niveaux de la grille ; les jours de l'année encore à venir valent −1 (un point à peine visible), ceux d'avant la
    /// première séance ou hors de l'année `nil` (rien).
    static func gridLevels(_ review: YearReview) -> [[Int?]] {
        review.regularity.weeks.map { week in week.map { $0.level ?? ($0.isUpcoming ? -1 : nil) } }
    }
}
