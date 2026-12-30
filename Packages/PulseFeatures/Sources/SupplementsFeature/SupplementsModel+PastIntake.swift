import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// An intake noted afterwards from the detail screen (« Prise passée »), for a forgotten day of the last 30, and an intake
/// deleted from « Dernières prises ».
extension SupplementsModel {
    /// Notes the intake taken at `date`. False, with the sheet's message, if it is refused (a day that already has one, a time
    /// not yet passed) or if saving fails.
    public func recordPastIntake(supplementID: UUID, at date: Date) async -> Bool {
        pastIntakeError = nil
        do {
            guard try await environment.service.take(supplementID: supplementID, at: date) else {
                pastIntakeError = String(localized: "Ce jour-là a déjà une prise, ou cette heure n'est pas encore passée.",
                                         bundle: .module)
                return false
            }
        } catch {
            pastIntakeError = String(localized: "Pulse n'a pas pu enregistrer ta prise.", bundle: .module)
            return false
        }
        intakeEdits += 1
        await load()
        let day = date.formatted(Self.dayStyle(.dateTime.weekday(.wide).day().month(.wide), calendar: environment.calendar))
        announce(String(localized: "Prise du \(day) notée", bundle: .module), false)
        return true
    }

    /// Deletes the intake: the stock gets back its dose and Apple Health loses the sample.
    public func deleteIntake(_ intake: SupplementIntake) async {
        do {
            try await environment.service.deleteIntake(id: intake.id)
        } catch {
            fail(String(localized: "Pulse n'a pas pu supprimer cette prise.", bundle: .module))
            return
        }
        intakeEdits += 1
        await load()
        announce(String(localized: "Prise supprimée", bundle: .module), false)
    }

    // MARK: - Choosing the day

    /// From midnight of the oldest of the 30 days of the detail screen to now.
    static func pastIntakeRange(now: Date, calendar: Calendar) -> ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        let oldest = calendar.date(byAdding: .day, value: 1 - SupplementRegularity.windowDays, to: today) ?? today
        return oldest...now
    }

    /// What the sheet proposes: the most recent day before today that was due and not taken, otherwise yesterday, at the
    /// supplement's planned time (noon for a supplement taken around a session).
    static func proposedPastIntake(for supplement: Supplement, history: SupplementHistory?, now: Date,
                                   calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let missed = history?.days.last { $0.isDue && !$0.isTaken && $0.date < today }?.date
        let day = missed ?? calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let minutes = plannedMinutes(of: supplement)
        let proposed = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
        let range = pastIntakeRange(now: now, calendar: calendar)
        return min(max(proposed, range.lowerBound), range.upperBound)
    }

    /// The planned time of the supplement, in minutes from midnight.
    static func plannedMinutes(of supplement: Supplement) -> Int {
        switch supplement.timing {
        case .fixedTime: supplement.timeOfDayMinutes ?? 8 * 60
        case .bedtime: supplement.timeOfDayMinutes ?? 22 * 60 + 30
        case .beforeWorkout, .afterWorkout: 12 * 60
        }
    }

    /// The intake already noted on the day of `date`, if any.
    static func intake(onDayOf date: Date, in history: SupplementHistory?, calendar: Calendar) -> SupplementIntake? {
        let day = calendar.startOfDay(for: date)
        return history?.days.first { $0.date == day }?.intake
    }

    /// « Déjà prise ce jour-là, à 8:04 » under the date picker when the chosen day already has an intake.
    static func alreadyTakenText(_ intake: SupplementIntake, calendar: Calendar) -> String {
        String(localized: "Déjà prise ce jour-là, à \(time(of: intake.takenAt, calendar: calendar)).", bundle: .module)
    }
}
