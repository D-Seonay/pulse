import Foundation
import PulseDomain
import PulseServices

/// What « Noter une activité » asks: the sport (and a name for « Autre activité »), the day, the start time, the duration, the
/// effort and a note. The activity must be over at the time of entry, like a past session.
public struct ActivityDraft: Sendable, Equatable {
    public static let durationRange = 10...300
    public static let durationStep = 5
    public static let rpeRange = 1...10
    static let defaultMinutes = 60
    static let nameLimit = 40

    public var type: ActivityType?
    /// The name of an « Autre activité »; ignored for the others.
    public var customName: String
    /// The day of the activity; only its date counts.
    public var day: Date
    /// The start time; only its hours and minutes count.
    public var startTime: Date
    public var durationMinutes: Int
    /// The felt effort, from 1 to 10; the sport's default until the user picks one.
    public var rpe: Int
    public var note: String

    public init(type: ActivityType? = nil, customName: String = "", day: Date, startTime: Date, durationMinutes: Int,
                rpe: Int = 5, note: String = "") {
        self.type = type
        self.customName = customName
        self.day = day
        self.startTime = startTime
        self.durationMinutes = durationMinutes
        self.rpe = rpe
        self.note = note
    }

    /// Today, one hour before the current full hour, for one hour (at 19:10, from 18:00 to 19:00), no sport chosen yet.
    public static func initial(now: Date, calendar: Calendar) -> ActivityDraft {
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let start = calendar.date(byAdding: .hour, value: -1, to: hour) ?? hour
        return ActivityDraft(day: start, startTime: start, durationMinutes: defaultMinutes)
    }

    /// Chooses `type`, and its default effort as long as the user has not picked one (`rpeWasPicked`).
    public mutating func choose(_ type: ActivityType, rpeWasPicked: Bool) {
        self.type = type
        if !rpeWasPicked { rpe = Self.defaultRPE(of: type) }
    }

    /// The family's effort, rounded to a whole point of the scale.
    static func defaultRPE(of type: ActivityType) -> Int {
        Int(type.defaultRPE.rounded())
    }

    /// The start: the date of `day` at the time of `startTime`.
    public func start(calendar: Calendar) -> Date? {
        let date = calendar.dateComponents([.year, .month, .day], from: day)
        let time = calendar.dateComponents([.hour, .minute], from: startTime)
        var components = DateComponents(year: date.year, month: date.month, day: date.day, hour: time.hour, minute: time.minute)
        components.timeZone = calendar.timeZone
        return calendar.date(from: components)
    }

    /// The title of the session: the name typed for « Autre activité », otherwise the sport's name.
    public var title: String {
        let typed = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let type else { return typed }
        if type == .other, !typed.isEmpty { return String(typed.prefix(Self.nameLimit)) }
        return type.localizedName
    }

    /// What prevents saving the activity, or `nil`.
    public func problem(now: Date, calendar: Calendar) -> String? {
        guard type != nil else {
            return String(localized: "Choisis une activité.", bundle: .module)
        }
        guard let start = start(calendar: calendar) else {
            return String(localized: "Cette date n'existe pas.", bundle: .module)
        }
        if start >= now {
            return String(localized: "L'heure de début doit être passée.", bundle: .module)
        }
        if start.addingTimeInterval(TimeInterval(durationMinutes * 60)) > now {
            return String(localized: "L'activité doit être finie : avance l'heure de début ou réduis la durée.", bundle: .module)
        }
        return nil
    }

    /// The finished session to save, or `nil` while `problem(now:calendar:)` says what is missing. The effort is the session's
    /// overall RPE: it counts in the load like any session's.
    public func session(now: Date, calendar: Calendar) -> WorkoutSession? {
        guard problem(now: now, calendar: calendar) == nil, let type, let start = start(calendar: calendar) else { return nil }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let effort = min(max(rpe, Self.rpeRange.lowerBound), Self.rpeRange.upperBound)
        return WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(TimeInterval(durationMinutes * 60)),
                              kind: .activity, source: .pulse, status: .completed, title: title,
                              overallRPE: Double(effort), note: trimmedNote.isEmpty ? nil : trimmedNote,
                              durationMinutes: Double(durationMinutes), activityType: type, createdAt: now, updatedAt: now)
    }
}
