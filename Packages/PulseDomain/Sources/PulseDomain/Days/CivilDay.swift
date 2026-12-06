import Foundation

/// La clé civile d'un jour, « 2026-11-27 » : la même à Paris et à New York, contrairement à minuit local. Les dépôts retrouvent
/// par elle les lignes « une par jour » (scores, check-ins, journal, semaine datée), quel que soit le fuseau qui les a écrites.
public enum CivilDay {
    /// « 2026-11-27 » pour `date` lue dans le fuseau de `calendar`, toujours en grégorien : un iPhone réglé sur le calendrier
    /// bouddhiste (Réglages > Calendrier) écrit la même clé qu'un iPad grégorien.
    public static func key(for date: Date, calendar: Calendar) -> String {
        let gregorian = gregorian(in: calendar)
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Minuit de ce jour civil (grégorien) dans le fuseau de `calendar` ; `nil` pour une clé illisible.
    public static func date(for key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let gregorian = gregorian(in: calendar)
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        return gregorian.date(from: components).map { gregorian.startOfDay(for: $0) }
    }

    /// Le calendrier grégorien du fuseau de `calendar`, dans lequel toutes les clés s'écrivent et se lisent.
    private static func gregorian(in calendar: Calendar) -> Calendar {
        if calendar.identifier == .gregorian { return calendar }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        gregorian.locale = Locale(identifier: "en_US_POSIX")
        return gregorian
    }
}
