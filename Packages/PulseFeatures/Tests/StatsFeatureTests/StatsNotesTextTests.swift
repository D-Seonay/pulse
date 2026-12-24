@testable import StatsFeature
import Testing

/// The written notes of the Stats tab (issue #333): what the chosen period does not change, what the load is worth, what
/// the baseline is.
@MainActor
struct StatsNotesTextTests {
    @Test func theLoadHasItsFormula() {
        #expect(LoadBarsCard.formula == "Charge = minutes × effort ressenti (de 1 à 10, estimé s'il n'est pas noté).")
    }

    @Test func theBaselineIsExplained() {
        #expect(BiometricMeasure.hrv.baselineNote == "Ligne de base : ta valeur habituelle, la médiane des 14 nuits d'avant.")
        #expect(BiometricMeasure.restingHeartRate.baselineNote
            == "Ligne de base : ta valeur habituelle, la moyenne des 7 nuits d'avant.")
    }

    @Test func viewsIgnoringThePeriodSaySo() {
        #expect(AttendanceSection.periodNote == "Seules la régularité et l'heure de début la plus fréquente suivent la période "
            + "choisie ; la grille montre toujours les 16 dernières semaines.")
        #expect(RecordsSection.periodNote == "Records de tout l'historique : la période choisie ne sert qu'à marquer ceux battus "
            + "pendant celle-ci, d'un gain ou de « nouveau ». « premier » : aucun résultat d'avant sur ce critère.")
        #expect(FitnessAgeText.periodNote
            == "Tiré de tes mesures de VO2 max des 90 derniers jours, quelle que soit la période.")
    }
}
