import Foundation
import PulseDesignSystem
import PulseLocaleTesting
import PulseServices
@testable import StatsFeature
import Testing

/// Les phrases qui remplacent des lignes vides, en français et en anglais : ce qui manque à une vue, les catégories à zéro
/// sous les barres, les mois sous la grille d'assiduité, la disposition des tuiles et les tranches des barres de charge.
struct StatsMissingTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    private static func date(_ month: Int, _ day: Int) -> Date {
        DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: month, day: day, hour: 12).date
            ?? .distantPast
    }

    /// Une semaine de sept jours à partir du lundi donné ; les jours après `today` sont à venir.
    private static func week(from monday: Date, today: Date = date(12, 31)) -> [AttendanceDay] {
        (0..<7).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: monday) ?? monday
            return AttendanceDay(date: day, level: 0, isFuture: day > today)
        }
    }

    // MARK: Catégories à zéro

    @Test func oneTwoOrThreeSetTypesWithoutASetMakeOneSentence() {
        #expect(StatsText.noSets(types: []) == nil)
        #expect(StatsText.noSets(types: [.warmup]) == "Aucune série d'échauffement.")
        #expect(StatsText.noSets(types: [.warmup, .drop]) == "Aucune série d'échauffement ou dégressive.")
        #expect(StatsText.noSets(types: [.warmup, .drop, .failure]) == "Aucune série d'échauffement, dégressive ou à l'échec.")
        #expect(StatsText.noSets(types: [.working]) == "Aucune série normale.")
        AppLanguage.inEnglish {
            #expect(StatsText.noSets(types: []) == nil)
            #expect(StatsText.noSets(types: [.warmup]) == "No warm-up sets.")
            #expect(StatsText.noSets(types: [.warmup, .drop]) == "No warm-up or drop sets.")
            #expect(StatsText.noSets(types: [.warmup, .drop, .failure]) == "No warm-up, drop, or failure sets.")
        }
    }

    @Test func repZonesWithoutASetMakeOneSentence() {
        #expect(StatsText.noSets(zones: []) == nil)
        #expect(StatsText.noSets(zones: [.high]) == "Aucune série de 13 reps et plus.")
        #expect(StatsText.noSets(zones: [.low, .high]) == "Aucune série de 1 à 5 reps ou 13 reps et plus.")
        #expect(StatsText.noSets(zones: [.low, .medium, .high]) == "Aucune série de 1 à 5 reps, 6 à 12 reps ou 13 reps et plus.")
        AppLanguage.inEnglish {
            #expect(StatsText.noSets(zones: [.high]) == "No sets of 13+ reps.")
            #expect(StatsText.noSets(zones: [.low, .high]) == "No sets of 1 to 5 reps or 13+ reps.")
            #expect(StatsText.noSets(zones: [.low, .medium, .high]) == "No sets of 1 to 5 reps, 6 to 12 reps, or 13+ reps.")
        }
    }

    // MARK: Ce qui manque

    private func tile(_ title: String, value: String? = nil, reason: String = "raison") -> StatsTileContent {
        StatsTileContent(title: title, value: value, emptyReason: reason)
    }

    @Test func eachMissingTileGetsOneLine() {
        let lines = StatsText.missingLines([
            tile("RPE moyen", reason: "aucune série notée sur la période"),
            tile("Durée moyenne", value: "1 h 03"),
            tile("Objectifs atteints", reason: "aucun exercice avec un objectif proposé sur la période")
        ])
        #expect(lines == ["RPE moyen : aucune série notée sur la période",
                          "Objectifs atteints : aucun exercice avec un objectif proposé sur la période"])
        #expect(StatsText.missingLines([tile("Durée moyenne", value: "1 h 03")]).isEmpty)
    }

    @Test func tilesMissingForTheSameReasonShareTheirLine() {
        let tiles = [tile("RPE moyen"), tile("Durée moyenne"), tile("Objectifs atteints")]
        #expect(StatsText.missingLines(tiles) == ["RPE moyen, durée moyenne et objectifs atteints : raison"])
        // Un sigle garde ses capitales au milieu de la phrase.
        #expect(StatsText.missingLines([tile("Durée moyenne"), tile("RPE moyen")]) == ["Durée moyenne et RPE moyen : raison"])
        AppLanguage.inEnglish {
            let english = [tile("Average RPE", reason: "reason"), tile("Goals reached", reason: "reason")]
            #expect(StatsText.missingLines(english) == ["Average RPE and goals reached: reason"])
        }
    }

    // MARK: Tuiles

    @Test func filledTilesNeverLeaveAnOrphan() {
        #expect(StatsTileRow.columns(for: 1) == 1)
        #expect(StatsTileRow.columns(for: 2) == 2)
        #expect(StatsTileRow.columns(for: 3) == 3)
        // Quatre tuiles : deux lignes de deux, pas trois et une.
        #expect(StatsTileRow.columns(for: 4) == 2)
    }

    // MARK: Assiduité

    @Test func theUsualHourIsOneLine() {
        #expect(StatsText.usualHourLine(18) == "Début de séance le plus fréquent : 18 h")
        AppLanguage.inEnglish {
            #expect(StatsText.usualHourLine(18) == "Most common workout start: 18:00")
        }
    }

    @Test func aMonthIsWrittenUnderTheWeekWhereItBegins() {
        // Lundis 21 et 28 sept., 5 oct., 26 oct. : octobre commence le jeudi de la deuxième, novembre le dimanche de la dernière.
        let weeks = [Self.week(from: Self.date(9, 21)), Self.week(from: Self.date(9, 28)), Self.week(from: Self.date(10, 5)),
                     Self.week(from: Self.date(10, 26))]
        #expect(StatsText.attendanceMonthLabels(weeks: weeks, calendar: Self.calendar) == [nil, "oct.", nil, "nov."])
        AppLanguage.inEnglish {
            #expect(StatsText.attendanceMonthLabels(weeks: weeks, calendar: Self.calendar) == [nil, "Oct", nil, "Nov"])
        }
    }

    @Test func aMonthThatBeginsLaterThisWeekIsNotWrittenYet() {
        // Lundi 30 nov. : le 1er décembre est demain.
        let current = Self.week(from: Self.date(11, 30), today: Self.date(11, 30))
        #expect(StatsText.attendanceMonthLabels(weeks: [current], calendar: Self.calendar) == [nil])
        let nextDay = Self.week(from: Self.date(11, 30), today: Self.date(12, 1))
        #expect(StatsText.attendanceMonthLabels(weeks: [nextDay], calendar: Self.calendar) == ["déc."])
    }

    // MARK: Barres de charge

    @Test func loadBarsStackStrengthRunThenRideEachWithItsPattern() {
        let bar = LoadBar(start: Self.date(11, 16), strength: 1_200, run: 300, ride: 0)
        #expect(LoadBarLayers.marks(of: bar) == [LoadBarLayer(discipline: .strength, start: 0, end: 1_200),
                                                LoadBarLayer(discipline: .run, start: 1_200, end: 1_500),
                                                LoadBarLayer(discipline: .ride, start: 1_500, end: 1_500)])
        // Une discipline sans charge ne se dessine pas.
        #expect(LoadBarLayers.layers(of: bar).map(\.discipline) == [.strength, .run])
        #expect(LoadBarLayers.layers(of: LoadBar(start: bar.start, strength: 0, run: 0, ride: 0)).isEmpty)
        // Trois motifs distincts, sans niveau de gris.
        #expect(LoadDiscipline.allCases.map(\.pattern) == [InkPattern.solid, .dots, .hatch])
    }
}
