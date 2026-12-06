import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseRecoveryEngine
@testable import StatsFeature
import Testing

/// Les textes de l'âge de forme, en français et en anglais : pluriels, bornes, écart et évolution, phrase de VoiceOver.
struct FitnessAgeTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private static let measuredAt = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 12, day: 3,
                                                   hour: 8).date ?? .distantPast

    private func estimate(_ years: Int, bound: FitnessAge.Bound? = nil, sex: Sex = .male, count: Int = 13, civil: Int? = 36,
                          gap: Int? = nil, reference: Double? = 42.54, change: Int? = nil) -> FitnessAgeEstimate {
        FitnessAgeEstimate(age: FitnessAge(years: years, bound: bound), sex: sex, vo2Max: 44.84, measuredAt: Self.measuredAt,
                           sampleCount: count, chronologicalAge: civil, gap: gap, referenceVO2Max: reference, change: change)
    }

    @Test func theAgeIsWrittenWithItsPluralAndItsBounds() {
        #expect(FitnessAgeText.age(FitnessAge(years: 32)) == "32 ans")
        #expect(FitnessAgeText.age(FitnessAge(years: 20, bound: .lower)) == "20 ans ou moins")
        #expect(FitnessAgeText.age(FitnessAge(years: 80, bound: .upper)) == "80 ans ou plus")
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.age(FitnessAge(years: 32)) == "32 years")
            #expect(FitnessAgeText.age(FitnessAge(years: 20, bound: .lower)) == "20 years or younger")
            #expect(FitnessAgeText.age(FitnessAge(years: 80, bound: .upper)) == "80 years or older")
        }
    }

    @Test func theGapIsSaidAgainstTheChronologicalAge() {
        #expect(FitnessAgeText.gap(estimate(32, gap: -4)) == "4 ans de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(37, gap: 1)) == "1 an de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(35, gap: -1)) == "1 an de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(38, gap: 2)) == "2 ans de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(36, gap: 0)) == "ton âge")
        #expect(FitnessAgeText.gap(estimate(20, bound: .lower, gap: -16)) == "au moins 16 ans de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(80, bound: .upper, civil: 79, gap: 1)) == "au moins 1 an de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(32, civil: nil, gap: nil)) == nil)
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.gap(estimate(32, gap: -4)) == "4 years younger than your age")
            #expect(FitnessAgeText.gap(estimate(37, gap: 1)) == "1 year older than your age")
            #expect(FitnessAgeText.gap(estimate(36, gap: 0)) == "your age")
            #expect(FitnessAgeText.gap(estimate(20, bound: .lower, gap: -16)) == "at least 16 years younger than your age")
        }
    }

    @Test func theChangeIsSaidAgainstThreeMonthsAgo() {
        #expect(FitnessAgeText.change(estimate(32, change: -1)) == "1 an de moins qu'il y a trois mois")
        #expect(FitnessAgeText.change(estimate(32, change: 2)) == "2 ans de plus qu'il y a trois mois")
        #expect(FitnessAgeText.change(estimate(32, change: 0)) == "comme il y a trois mois")
        #expect(FitnessAgeText.change(estimate(32, change: nil)) == nil)
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.change(estimate(32, change: -1)) == "1 year younger than three months ago")
            #expect(FitnessAgeText.change(estimate(32, change: 2)) == "2 years older than three months ago")
            #expect(FitnessAgeText.change(estimate(32, change: 0)) == "same as three months ago")
        }
    }

    @Test func voiceOverReadsTheCardInOneSentence() {
        let full = estimate(32, gap: -4, change: -1)
        #expect(FitnessAgeText.spoken(full) == "Âge de forme, 32 ans, 4 ans de moins que ton âge, 1 an de moins qu'il y a trois mois")
        #expect(FitnessAgeText.spoken(estimate(32, civil: nil))
            == "Âge de forme, 32 ans, \(FitnessAgeText.birthDateInvite)")
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.spoken(full)
                == "Fitness age, 32 years, 4 years younger than your age, 1 year younger than three months ago")
        }
    }

    @Test func theDetailGivesTheMeasureItsDateAndTheReference() {
        let today = Self.measuredAt.addingTimeInterval(3 * 86_400)
        #expect(FitnessAgeText.vo2Max(44.84) == "44,8 mL/kg/min")
        #expect(FitnessAgeText.vo2MaxSpoken(44.84) == "44,8 millilitres par kilo et par minute")
        #expect(FitnessAgeText.measures(estimate(32), calendar: Self.calendar, today: today)
            == "Médiane de 13 mesures sur 90 jours. Dernière mesure le 3 déc.")
        #expect(FitnessAgeText.measures(estimate(32, count: 1), calendar: Self.calendar, today: today)
            == "1 mesure sur 90 jours, le 3 déc.")
        #expect(FitnessAgeText.referenceCaption(estimate(32)) == "Moyenne des hommes de 36 ans")
        #expect(FitnessAgeText.referenceCaption(estimate(32, sex: .female)) == "Moyenne des femmes de 36 ans")
        #expect(FitnessAgeText.referenceCaption(estimate(32, sex: .unspecified)) == "Moyenne des hommes et des femmes de 36 ans")
        #expect(FitnessAgeText.referenceCaption(estimate(32, civil: nil, reference: nil)) == nil)
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.vo2Max(44.84) == "44.8 mL/kg/min")
            #expect(FitnessAgeText.referenceCaption(estimate(32, sex: .female)) == "Average for women aged 36")
            #expect(FitnessAgeText.measures(estimate(32, count: 1), calendar: Self.calendar, today: today)
                == "1 measurement in 90 days, on Dec 3")
        }
    }

    /// Un repère d'entraînement : aucun texte ne parle d'âge biologique, d'âge du cœur ou d'âge réel.
    @Test func noTextSoundsLikeADiagnosis() {
        let texts = [FitnessAgeText.title, FitnessAgeText.disclaimer, FitnessAgeText.method(sex: .male),
                     FitnessAgeText.method(sex: .unspecified), FitnessAgeText.source, FitnessAgeText.whatMovesIt,
                     FitnessAgeText.noMeasurement, FitnessAgeText.watchHint, FitnessAgeText.authorizationReason]
        let forbidden = ["biologique", "âge du cœur", "âge réel", "espérance", "biological", "heart age", "real age", "expectancy"]
        let english = AppLanguage.inEnglish {
            [FitnessAgeText.title, FitnessAgeText.disclaimer, FitnessAgeText.method(sex: .male), FitnessAgeText.source,
             FitnessAgeText.whatMovesIt]
        }
        #expect(english.first == "Fitness age")
        for text in texts + english {
            #expect(forbidden.allSatisfy { !text.localizedCaseInsensitiveContains($0) }, "\(text)")
        }
        #expect(FitnessAgeText.disclaimer == "Repère d'entraînement, pas un avis médical.")
        #expect(FitnessAgeText.watchHint
            == "L'Apple Watch mesure ta VO2 max pendant une marche, une course ou une randonnée en extérieur d'au moins 20 minutes.")
    }
}
