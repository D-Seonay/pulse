// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
@testable import SupplementsFeature
import Testing

/// La fiche d'un complément : ses textes, l'historique des 30 jours et le complément relu après une prise ou un archivage.
@MainActor
struct SupplementsDetailTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    /// Vendredi 20 novembre 2026, 9:00.
    private let now = DateComponents(calendar: Self.calendar, timeZone: Self.calendar.timeZone, year: 2026, month: 11, day: 20,
                                     hour: 9).date!

    private func supplement(_ name: String = "Créatine", timing: SupplementTiming = .fixedTime, minutes: Int? = 480,
                            days: SupplementDays = .everyDay, weekdays: [Weekday] = [], createdDaysAgo: Int = 40,
                            stock: Double? = nil, threshold: Double? = nil) -> Supplement {
        let created = Self.calendar.date(byAdding: .day, value: -createdDaysAgo, to: now)!
        return Supplement(name: name, form: .powder, dose: 5, unit: .gram, timing: timing, timeOfDayMinutes: minutes, days: days,
                          customWeekdays: weekdays, stockDoses: stock, lowStockThreshold: threshold, order: 0,
                          createdAt: created, updatedAt: created)
    }

    private func intake(_ supplement: Supplement, daysAgo: Int, hour: Int = 8, minute: Int = 4) -> SupplementIntake {
        let day = Self.calendar.date(byAdding: .day, value: -daysAgo, to: Self.calendar.startOfDay(for: now))!
        let takenAt = Self.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        return SupplementIntake(supplementID: supplement.id, takenAt: takenAt, dose: supplement.dose, createdAt: takenAt,
                                updatedAt: takenAt)
    }

    private func model(_ supplements: [Supplement], intakes: [SupplementIntake] = []) -> SupplementsModel {
        let now = now
        let repository = InMemorySupplementRepository(supplements: supplements, intakes: intakes)
        let service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(),
                                        profiles: InMemoryProfileRepository(), workouts: InMemoryWorkoutRepository(),
                                        reminders: nil, health: nil, calendar: Self.calendar, now: { now })
        return SupplementsModel(environment: SupplementsEnvironment(service: service,
                                                                    notifications: StubNotificationAuthorizer(granted: true),
                                                                    calendar: Self.calendar, now: { now }))
    }

    private func item(_ supplement: Supplement, intake: SupplementIntake? = nil, plannedMinutes: Int = 480,
                      workoutFinished: Bool = false) -> SupplementDueItem {
        SupplementDueItem(supplement: supplement, moment: .morning, plannedMinutes: plannedMinutes, intake: intake,
                          isWorkoutFinished: workoutFinished)
    }

    // MARK: Textes

    @Test func todaySaysWhenItWasTakenOrIsDue() {
        let creatine = supplement()
        #expect(SupplementsModel.todayStatus(nil, calendar: Self.calendar) == "Pas prévu aujourd'hui")
        #expect(SupplementsModel.todayStatus(item(creatine), calendar: Self.calendar) == "Prévu à 8:00")
        #expect(SupplementsModel.todayStatus(item(creatine, intake: intake(creatine, daysAgo: 0)), calendar: Self.calendar)
            == "Pris à 8:04")
        let whey = supplement("Whey", timing: .afterWorkout, minutes: nil)
        #expect(SupplementsModel.todayStatus(item(whey), calendar: Self.calendar) == "Prévu après la séance")
        #expect(SupplementsModel.todayStatus(item(whey, plannedMinutes: 18 * 60 + 15, workoutFinished: true),
                                             calendar: Self.calendar) == "Prévu à 18:15")
    }

    @Test func scheduleNamesTheMomentAndItsTime() {
        #expect(SupplementsModel.scheduleText(supplement(), item: nil) == "Heure fixe · 8:00")
        let bed = supplement(timing: .bedtime, minutes: 22 * 60 + 30)
        #expect(SupplementsModel.scheduleText(bed, item: nil) == "Au coucher · 22:30")
        // Dû aujourd'hui, l'heure du coucher est celle du jour : elle suit les nuits.
        #expect(SupplementsModel.scheduleText(bed, item: item(bed, plannedMinutes: 22 * 60 + 50)) == "Au coucher · 22:50")
        #expect(SupplementsModel.scheduleText(supplement(timing: .beforeWorkout, minutes: nil), item: nil) == "Avant la séance")
    }

    /// Issue #268 : en anglais américain, les heures se lisent sur 12 h (« 8:04 PM »), pas sur 24 h.
    @Test func timesFollowTheRegionClockInEnglish() {
        let creatine = supplement()
        let texts = AppLanguage.inEnglish {
            [SupplementsModel.todayStatus(item(creatine), calendar: Self.calendar),
             SupplementsModel.todayStatus(item(creatine, intake: intake(creatine, daysAgo: 0)), calendar: Self.calendar),
             SupplementsModel.scheduleText(supplement(timing: .bedtime, minutes: 22 * 60 + 30), item: nil),
             SupplementText.time(minutes: 20 * 60 + 4)]
        }.map { $0.replacing("\u{202F}", with: " ").replacing("\u{00A0}", with: " ") }
        #expect(texts == ["Due at 8:00 AM", "Taken at 8:04 AM", "At bedtime · 10:30 PM", "8:04 PM"])
    }

    @Test func customDaysAreListedFromMonday() {
        let french = Locale(identifier: "fr_FR")
        let custom = supplement(days: .custom, weekdays: [.friday, .monday, .wednesday])
        #expect(SupplementsModel.daysText(custom, locale: french) == "lun., mer., ven.")
        #expect(SupplementsModel.daysText(custom, locale: Locale(identifier: "en_US")) == "Mon, Wed, Fri")
        #expect(SupplementsModel.daysText(supplement(), locale: french) == "Tous les jours")
        #expect(SupplementsModel.daysText(supplement(days: .trainingDays), locale: french) == "Jours d'entraînement")
    }

    @Test func regularityAndStockReadAsSentences() {
        #expect(SupplementsModel.regularityDetail(SupplementRegularity(takenDays: 18, dueDays: 21))
            == "18 jours pris sur 21 prévus")
        #expect(SupplementsModel.regularityDetail(SupplementRegularity(takenDays: 1, dueDays: 1)) == "1 jour pris sur 1 prévu")
        #expect(SupplementsModel.regularityDetail(SupplementRegularity(takenDays: 0, dueDays: 0)) == "Pas encore de jour prévu")
        #expect(SupplementsModel.regularityDetail(nil) == "Pas encore de jour prévu")
        #expect(SupplementsModel.thresholdText(supplement(stock: 30, threshold: 7)) == "Alerte à 7 doses")
        #expect(SupplementsModel.thresholdText(supplement(stock: 30)) == nil)
        #expect(SupplementsModel.reminderText(true) == "Activé")
        #expect(SupplementsModel.reminderText(false) == "Désactivé")
    }

    @Test func anIntakeReadsWithItsDayTimeAndDose() {
        let creatine = supplement()
        let yesterday = intake(creatine, daysAgo: 1, hour: 21, minute: 4)
        #expect(SupplementsModel.intakeDayText(yesterday.takenAt, calendar: Self.calendar) == "jeu. 19 nov.")
        #expect(SupplementsModel.time(of: yesterday.takenAt, calendar: Self.calendar) == "21:04")
        #expect(SupplementsModel.intakeSpoken(yesterday, unit: .gram, calendar: Self.calendar)
            == "jeudi 19 novembre, 21 heures 4, 5 grammes")
    }

    // MARK: Historique

    @Test func historyCoversThirtyDaysOldestFirstWithDueAndTakenDays() async throws {
        // Lundi, mercredi et vendredi ; pris aujourd'hui (vendredi) et lundi, et un mardi hors programme.
        let creatine = supplement(days: .custom, weekdays: [.monday, .wednesday, .friday])
        let intakes = [intake(creatine, daysAgo: 0), intake(creatine, daysAgo: 4, hour: 7), intake(creatine, daysAgo: 3),
                       intake(creatine, daysAgo: 45)]
        let model = model([creatine], intakes: intakes)
        let history = try #require(await model.history(for: creatine.id))

        #expect(history.days.count == 30)
        #expect(history.days.last?.date == Self.calendar.startOfDay(for: now))
        #expect(history.days.first.map { Self.calendar.dateComponents([.day], from: $0.date, to: now).day } == 29)
        let today = try #require(history.days.last)
        #expect(today.isDue && today.isTaken)
        let monday = history.days[history.days.count - 5]
        #expect(monday.isDue && monday.isTaken)
        let tuesday = history.days[history.days.count - 4]
        #expect(!tuesday.isDue && tuesday.isTaken)
        let wednesday = history.days[history.days.count - 3]
        #expect(wednesday.isDue && !wednesday.isTaken)
        // Les prises de la fenêtre, la plus récente d'abord ; celle d'il y a 45 jours n'y est pas.
        #expect(history.intakes.map(\.id) == [intakes[0].id, intakes[2].id, intakes[1].id])
    }

    @Test func daysBeforeCreationAreNotDue() async throws {
        let creatine = supplement(createdDaysAgo: 2)
        let history = try #require(await model([creatine]).history(for: creatine.id))
        #expect(history.days.filter(\.isDue).count == 3)
    }

    @Test func anArchivedSupplementHasNoDetail() async throws {
        let creatine = supplement()
        let model = model([creatine], intakes: [intake(creatine, daysAgo: 1)])
        await model.load()
        #expect(model.supplement(id: creatine.id)?.name == "Créatine")
        await model.archive(creatine)
        #expect(model.supplement(id: creatine.id) == nil)
        #expect(try #require(await model.history(for: creatine.id)) == .empty)
    }
}
// swiftlint:enable force_unwrapping
