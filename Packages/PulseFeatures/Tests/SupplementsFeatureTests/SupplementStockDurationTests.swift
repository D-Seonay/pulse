import Foundation
import PulseDomain
import PulseLocaleTesting
@testable import SupplementsFeature
import Testing

/// How long a supplement's stock lasts at its planned pace, on its detail page.
@MainActor
struct SupplementStockDurationTests {
    private func supplement(days: SupplementDays, weekdays: [Weekday] = [], stock: Double?) -> Supplement {
        let created = Date(timeIntervalSince1970: 0)
        return Supplement(name: "Créatine", form: .powder, dose: 5, unit: .gram, timing: .fixedTime, timeOfDayMinutes: 480,
                          days: days, customWeekdays: weekdays, stockDoses: stock, lowStockThreshold: nil, order: 0,
                          createdAt: created, updatedAt: created)
    }

    @Test func dailyStockLastsInWeeksFromTwoWeeks() {
        #expect(SupplementsModel.stockDurationText(supplement(days: .everyDay, stock: 38)) == "environ 5 semaines")
        #expect(SupplementsModel.stockDurationText(supplement(days: .everyDay, stock: 9)) == "environ 9 jours")
        #expect(SupplementsModel.stockDurationText(supplement(days: .everyDay, stock: 1)) == "environ 1 jour")
    }

    @Test func customDaysStretchTheStock() {
        let threeDays = supplement(days: .custom, weekdays: [.monday, .wednesday, .friday], stock: 6)
        #expect(SupplementsModel.stockDurationText(threeDays) == "environ 2 semaines")
    }

    @Test func noEstimateWithoutAStockOrOnTrainingDays() {
        #expect(SupplementsModel.stockDurationText(supplement(days: .everyDay, stock: nil)) == nil)
        #expect(SupplementsModel.stockDurationText(supplement(days: .trainingDays, stock: 20)) == nil)
    }
}
