import Foundation
import PulseDomain

/// Les textes des blocs de programme (#247), partagés par l'accueil, « Pourquoi », le Planning et l'éditeur de programme.
public enum BlockText {
    /// « Accumulation », « Intensification », « Décharge ».
    public static func phaseName(_ phase: BlockPhase) -> String {
        switch phase {
        case .accumulation: String(localized: "Accumulation", bundle: .module)
        case .intensification: String(localized: "Intensification", bundle: .module)
        case .deload: String(localized: "Décharge", bundle: .module)
        }
    }

    /// « Semaine 3 / 6 · Accumulation ».
    public static func weekLine(_ week: BlockWeek) -> String {
        line(week, detail: phaseName(week.phase))
    }

    /// « Semaine 3 sur 6, accumulation », pour VoiceOver.
    public static func weekLineSpoken(_ week: BlockWeek) -> String {
        let phase = phaseName(week.phase).lowercased(with: PulseLocale.current)
        return String(localized: "Semaine \(week.number) sur \(week.total), \(phase)", bundle: .module)
    }

    /// La ligne de la carte « Séance du jour » : la semaine et sa consigne, « Semaine 5 / 6 · Intensification : RPE visé + 0,5 » ;
    /// la phase seule pendant l'accumulation. `isDeload` : une décharge allège la séance du jour (prévue ou anticipée).
    public static func sessionNote(_ today: BlockToday, isDeload: Bool) -> String {
        switch today.week.phase {
        case .accumulation:
            return weekLine(today.week)
        case .intensification:
            guard !isDeload else { return weekLine(today.week) }
            return line(today.week, detail: String(localized: "Intensification : RPE visé + 0,5", bundle: .module))
        case .deload:
            if today.plannedDeloadSkipped && !isDeload {
                return line(today.week, detail: String(localized: "décharge déjà faite, semaine normale", bundle: .module))
            }
            return line(today.week, detail: String(localized: "Décharge prévue : volume −40 %, charges −10 %", bundle: .module))
        }
    }

    /// Une durée de bloc : « 6 semaines ».
    public static func duration(weeks: Int) -> String {
        String(localized: "\(weeks) semaines", bundle: .module)
    }

    private static func line(_ week: BlockWeek, detail: String) -> String {
        String(localized: "Semaine \(week.number) / \(week.total) · \(detail)", bundle: .module)
    }
}
