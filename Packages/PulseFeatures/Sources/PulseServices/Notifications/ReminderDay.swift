import Foundation

/// Le jour civil d'un rappel, écrit « 2026-11-20 » dans la notification (#216). Minuit local, écrit en instant absolu, change de
/// jour avec le fuseau : un rappel planifié à Paris pour le 20 et touché à New York datait la prise du 19. La clé, elle, se
/// relit dans le fuseau du moment : le 20 reste le 20.
public enum ReminderDay {
    /// « 2026-11-20 » pour `day` lu dans le fuseau de `calendar`, toujours en grégorien.
    public static func key(for day: Date, calendar: Calendar) -> String {
        let parts = gregorian(in: calendar).dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Minuit de ce jour civil dans le fuseau de `calendar` ; `nil` pour une clé illisible.
    public static func day(forKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2],
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        let gregorian = gregorian(in: calendar)
        return gregorian.date(from: DateComponents(year: year, month: month, day: day)).map { gregorian.startOfDay(for: $0) }
    }

    /// Le jour d'un rappel lu dans le `userInfo` de sa notification : la clé civile quand elle y est, sinon l'instant absolu
    /// des rappels planifiés par une version d'avant, encore en attente à la mise à jour.
    public static func day(key: Any?, legacyTimestamp: Any?, calendar: Calendar) -> Date? {
        if let key = key as? String, let day = day(forKey: key, calendar: calendar) { return day }
        return (legacyTimestamp as? TimeInterval).map(Date.init(timeIntervalSince1970:))
    }

    private static func gregorian(in calendar: Calendar) -> Calendar {
        if calendar.identifier == .gregorian { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}
