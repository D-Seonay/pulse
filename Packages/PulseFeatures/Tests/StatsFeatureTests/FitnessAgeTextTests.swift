import Foundation
import PulseDesignSystem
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

    private static let today = measuredAt.addingTimeInterval(3 * 86_400)

    private func spoken(_ estimate: FitnessAgeEstimate) -> String {
        FitnessAgeText.spoken(estimate, calendar: Self.calendar, today: Self.today)
    }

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

    @Test func theNumberAndItsUnitAreSplitForTheCard() {
        func parts(_ years: Int, _ bound: FitnessAge.Bound? = nil) -> [String] {
            let parts = FitnessAgeText.ageParts(FitnessAge(years: years, bound: bound))
            return [parts.number, parts.unit]
        }
        #expect(parts(32) == ["32", "ans"])
        #expect(parts(20, .lower) == ["20", "ans ou moins"])
        #expect(parts(80, .upper) == ["80", "ans ou plus"])
        // Le pluriel suit le mécanisme du catalogue, même hors de l'échelle.
        #expect(parts(1) == ["1", "an"])
        AppLanguage.inEnglish {
            #expect(parts(32) == ["32", "years"])
            #expect(parts(1) == ["1", "year"])
            #expect(parts(20, .lower) == ["20", "years or younger"])
            #expect(parts(80, .upper) == ["80", "years or older"])
        }
    }

    @Test func theGapIsSaidAgainstTheChronologicalAge() {
        #expect(FitnessAgeText.gap(estimate(32, gap: -4)) == "4 ans de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(37, gap: 1)) == "1 an de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(35, gap: -1)) == "1 an de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(38, gap: 2)) == "2 ans de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(36, gap: 0)) == "C'est ton âge")
        #expect(FitnessAgeText.gap(estimate(20, bound: .lower, gap: -16)) == "au moins 16 ans de moins que ton âge")
        #expect(FitnessAgeText.gap(estimate(80, bound: .upper, civil: 79, gap: 1)) == "au moins 1 an de plus que ton âge")
        #expect(FitnessAgeText.gap(estimate(32, civil: nil, gap: nil)) == nil)
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.gap(estimate(32, gap: -4)) == "4 years younger than your age")
            #expect(FitnessAgeText.gap(estimate(37, gap: 1)) == "1 year older than your age")
            #expect(FitnessAgeText.gap(estimate(36, gap: 0)) == "Same as your age")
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
        #expect(spoken(full) == """
        Âge de forme, 32 ans, 4 ans de moins que ton âge, 1 an de moins qu'il y a trois mois, 13 mesures, la dernière le 3 déc., \
        Repère d'entraînement, pas un avis médical.
        """)
        #expect(spoken(estimate(32, civil: nil)).hasPrefix("Âge de forme, 32 ans, \(FitnessAgeText.birthDateInvite), 13 mesures"))
        AppLanguage.inEnglish {
            #expect(spoken(full) == """
            Fitness age, 32 years, 4 years younger than your age, 1 year younger than three months ago, 13 measurements, \
            the latest on Dec 3, A training benchmark, not medical advice.
            """)
        }
    }

    @Test func theCardSaysWhatTheNumberRestsOn() {
        func basis(_ estimate: FitnessAgeEstimate) -> String {
            FitnessAgeText.basis(estimate, calendar: Self.calendar, today: Self.today)
        }
        #expect(basis(estimate(32, count: 1)) == "1 mesure, le 3 déc.")
        #expect(basis(estimate(32, count: 6)) == "6 mesures, la dernière le 3 déc.")
        AppLanguage.inEnglish {
            #expect(basis(estimate(32, count: 1)) == "1 measurement, on Dec 3")
            #expect(basis(estimate(32, count: 6)) == "6 measurements, the latest on Dec 3")
        }
    }

    @Test func anUnspecifiedSexIsSaidOnTheCard() {
        let note = "Hommes et femmes confondus : précise ton sexe dans ton profil pour un repère plus juste."
        let lines = FitnessAgeText.details(estimate(24, sex: .unspecified, gap: -12), calendar: Self.calendar, today: Self.today)
        #expect(lines == ["12 ans de moins que ton âge", "13 mesures, la dernière le 3 déc.", note])
        #expect(spoken(estimate(24, sex: .unspecified, gap: -12)).contains(note))
        #expect(!spoken(estimate(24, sex: .female, gap: -12)).contains(note))
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.unspecifiedSexNote == "Men and women together: add your sex in your profile for a closer benchmark.")
        }
    }

    @Test func theDetailGivesTheMeasureItsDateAndTheReference() {
        let today = Self.today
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
        // Hors de 20–80 ans, la valeur affichée est celle de la borne : la légende ne cite pas l'âge réel.
        #expect(FitnessAgeText.referenceCaption(estimate(20, bound: .lower, civil: 17)) == "Moyenne des hommes de 20 ans ou moins")
        #expect(FitnessAgeText.referenceCaption(estimate(60, sex: .female, civil: 84)) == "Moyenne des femmes de 80 ans ou plus")
        #expect(FitnessAgeText.referenceCaption(estimate(32, civil: 20)) == "Moyenne des hommes de 20 ans")
        #expect(FitnessAgeText.referenceCaption(estimate(32, civil: 80)) == "Moyenne des hommes de 80 ans")
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.vo2Max(44.84) == "44.8 mL/kg/min")
            #expect(FitnessAgeText.referenceCaption(estimate(32, sex: .female)) == "Average for women aged 36 years")
            #expect(FitnessAgeText.referenceCaption(estimate(20, bound: .lower, civil: 17)) == "Average for men aged 20 years or younger")
            #expect(FitnessAgeText.measures(estimate(32, count: 1), calendar: Self.calendar, today: today)
                == "1 measurement in 90 days, on Dec 3")
        }
    }

    // MARK: - Carte en trame de points

    @Test func theGapIsWrittenOnTwoLinesNextToTheNumber() {
        #expect(FitnessAgeText.gapLines(estimate(32, gap: -4)) == ["4 ans de moins", "que ton âge"])
        #expect(FitnessAgeText.gapLines(estimate(37, gap: 1)) == ["1 an de plus", "que ton âge"])
        #expect(FitnessAgeText.gapLines(estimate(20, bound: .lower, gap: -16)) == ["au moins 16 ans de moins", "que ton âge"])
        #expect(FitnessAgeText.gapLines(estimate(80, bound: .upper, civil: 79, gap: 1)) == ["au moins 1 an de plus", "que ton âge"])
        #expect(FitnessAgeText.gapLines(estimate(36, gap: 0)) == ["C'est ton âge"])
        #expect(spoken(estimate(36, gap: 0)).hasPrefix("Âge de forme, 36 ans, C'est ton âge, 13 mesures"))
        #expect(FitnessAgeText.gapLines(estimate(32, civil: nil, gap: nil)).isEmpty)
        // Les deux lignes disent la même chose que la phrase de VoiceOver.
        #expect(FitnessAgeText.gapLines(estimate(32, gap: -4)).joined(separator: " ") == FitnessAgeText.gap(estimate(32, gap: -4)))
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.gapLines(estimate(32, gap: -4)) == ["4 years younger", "than your age"])
            #expect(FitnessAgeText.gapLines(estimate(36, gap: 0)) == ["Same as your age"])
            #expect(FitnessAgeText.gapLines(estimate(37, gap: 1)) == ["1 year older", "than your age"])
            #expect(FitnessAgeText.gapLines(estimate(20, bound: .lower, gap: -16)) == ["at least 16 years younger", "than your age"])
            #expect(FitnessAgeText.gapLines(estimate(32, gap: -4)).joined(separator: " ") == FitnessAgeText.gap(estimate(32, gap: -4)))
        }
    }

    @Test func aSingleMeasureIsAReserveOnTheCard() {
        func reserves(_ estimate: FitnessAgeEstimate) -> [String] {
            FitnessAgeText.reserves(estimate, calendar: Self.calendar, today: Self.today)
        }
        let single = "Une seule mesure, le 3 déc. Le chiffre se précisera avec les prochaines sorties."
        #expect(reserves(estimate(32, count: 1)) == [single])
        #expect(reserves(estimate(32, count: 2)).isEmpty)
        #expect(reserves(estimate(32, sex: .unspecified)) == [FitnessAgeText.unspecifiedSexNote])
        #expect(reserves(estimate(32, sex: .unspecified, count: 1)) == [single, FitnessAgeText.unspecifiedSexNote])
        AppLanguage.inEnglish {
            #expect(reserves(estimate(32, count: 1)) == ["Only one measurement, on Dec 3. The number will sharpen with your next outings."])
        }
    }

    @Test func theLegendNamesTheFilledDotAndTheRing() {
        #expect(FitnessAgeText.title == "Âge de forme")
        #expect(FitnessAgeText.ownAgeLegend(years: 36) == "Ton âge, 36 ans")
        #expect(FitnessAgeText.ownAgeLegend(years: 21) == "Ton âge, 21 ans")
        AppLanguage.inEnglish {
            #expect(FitnessAgeText.ownAgeLegend(years: 36) == "Your age, 36")
        }
    }

    @Test func theScaleRunsFrom20To80EveryTwoYears() {
        let scale = FitnessAgeScale.dots(estimate(32))
        #expect(scale.count == 31)
        #expect(scale.prefix(7).allSatisfy { $0 == .filled } && scale[8] == .ring && scale[7] == .faint)
        #expect(FitnessAgeScale.labels.map(\.index) == [0, 10, 20, 30])
        #expect(FitnessAgeScale.labels.map(\.text) == ["20", "40", "60", "80 ans"])
        // Les bornes : le premier point seul, ou toute la rangée.
        #expect(FitnessAgeScale.dots(estimate(20, bound: .lower)).filter { $0 == .filled }.count == 1)
        #expect(FitnessAgeScale.dots(estimate(80, bound: .upper, civil: 60)).filter { $0 == .faint }.isEmpty)
        // Sans date de naissance ou hors de 20 à 80 ans : pas d'anneau, et la légende ne cite pas l'âge.
        for civil in [nil, 17, 84] as [Int?] {
            let estimate = estimate(32, civil: civil)
            #expect(FitnessAgeScale.dots(estimate).allSatisfy { $0 == .filled || $0 == .faint })
            #expect(FitnessAgeScale.ownAge(estimate) == nil)
        }
        #expect(FitnessAgeScale.ownAge(estimate(32)) == 36)
        AppLanguage.inEnglish {
            #expect(FitnessAgeScale.labels.map(\.text) == ["20", "40", "60", "80 years"])
        }
    }

    /// Un repère d'entraînement : aucun texte ne parle d'âge biologique, d'âge du cœur ou d'âge réel.
    @Test func noTextSoundsLikeADiagnosis() {
        let texts = [FitnessAgeText.title, FitnessAgeText.disclaimer, FitnessAgeText.method(sex: .male),
                     FitnessAgeText.method(sex: .unspecified), FitnessAgeText.source, FitnessAgeText.whatMovesIt,
                     FitnessAgeText.noMeasurement, FitnessAgeText.watchHint, FitnessAgeText.authorizationReason,
                     FitnessAgeText.healthAccessReason, FitnessAgeText.unspecifiedSexNote]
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
            == "L'Apple Watch estime ta VO2 max pendant une marche, une course ou une randonnée en extérieur d'au moins 20 minutes.")
    }

    /// La VO2 max de l'Apple Watch est une estimation : aucun texte ne dit qu'elle la mesure.
    @Test func theWatchEstimatesTheVO2Max() {
        let french = [FitnessAgeText.method(sex: .male), FitnessAgeText.method(sex: .unspecified), FitnessAgeText.watchHint]
        let english = AppLanguage.inEnglish {
            [FitnessAgeText.method(sex: .male), FitnessAgeText.method(sex: .unspecified), FitnessAgeText.watchHint]
        }
        #expect(french.allSatisfy { $0.contains("estim") && !$0.contains("mesurée par") && !$0.contains("mesure ta") })
        #expect(english.allSatisfy { $0.contains("estimate") && !$0.contains("measure") })
        #expect(FitnessAgeText.connectHealth == "Connecter Apple Santé" && FitnessAgeText.authorize == "Autoriser la VO2 max")
    }
}
