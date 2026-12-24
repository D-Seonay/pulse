import Foundation
import PulseDomain

/// What Siri and the Shortcuts app answer to Pulse's shortcuts: the score of the day and its state, the intake of a supplement.
public enum ShortcutText {
    /// The score saved for the day of `now`; `nil` until it is computed (before 04:00, or night not read yet).
    public static func todaysRecovery(_ recoveries: [DailyRecovery], now: Date, calendar: Calendar) -> DailyRecovery? {
        recoveries.filter { calendar.isDate($0.day, inSameDayAs: now) }.max { $0.updatedAt < $1.updatedAt }
    }

    /// « Ton score de récupération est de 72 sur 100 : forme optimale. »; the state is always said, and a score estimated
    /// from the check-in says so too. `calibration` is the spoken marker of the Today tab (« en calibration, 9 nuits »,
    /// `FactorFormatter.spokenMarker`): said after the state when the Today tab shows it, never for an estimated score.
    public static func recoveryScore(_ recovery: DailyRecovery?, calibration: String? = nil) -> String {
        guard let recovery else {
            return String(localized: "Ton score de récupération n'est pas encore prêt. Ouvre Pulse pour le calculer.", bundle: .module)
        }
        let score = Int(recovery.score.rounded())
        let state = recovery.category.sentenceName
        if recovery.isEstimated {
            return String(localized: "Ton score de récupération est estimé à \(score) sur 100 : \(state).", bundle: .module)
        }
        if let calibration, !calibration.isEmpty {
            return String(localized: "Ton score de récupération est de \(score) sur 100 : \(state), \(calibration).", bundle: .module)
        }
        return String(localized: "Ton score de récupération est de \(score) sur 100 : \(state).", bundle: .module)
    }

    /// The answer after « J'ai pris ma créatine ».
    public static func supplement(_ outcome: SupplementShortcut.Outcome, name: String) -> String {
        switch outcome {
        case .taken: String(localized: "C'est noté : prise de \(name) cochée pour aujourd'hui.", bundle: .module)
        case .alreadyTaken: String(localized: "La prise de \(name) est déjà cochée aujourd'hui.", bundle: .module)
        case .unknown: String(localized: "Ce complément n'est plus dans Pulse.", bundle: .module)
        }
    }
}

/// The choice of supplement for a « J'ai pris… » shortcut: the order of the suggestions, the search by name and the meaning
/// of a refused intake.
public enum SupplementShortcut {
    public enum Outcome: Sendable, Equatable {
        case taken
        case alreadyTaken
        /// The supplement was deleted between the question and the answer.
        case unknown
    }

    /// The non-archived supplements, offered in this order: those of the day still to take (by planned time), those of the day
    /// already taken, then the others (in list order).
    public static func suggestions(_ overview: SupplementOverview) -> [Supplement] {
        let due = overview.items.sorted { lhs, rhs in
            if lhs.isTaken != rhs.isTaken { return !lhs.isTaken }
            if lhs.plannedMinutes != rhs.plannedMinutes { return lhs.plannedMinutes < rhs.plannedMinutes }
            return lhs.supplement.order < rhs.supplement.order
        }.map(\.supplement)
        let dueIDs = Set(due.map(\.id))
        let others = overview.supplements.filter { !dueIDs.contains($0.id) }.sorted { $0.order < $1.order }
        return due + others
    }

    /// The supplements whose name contains the search, or is contained in it (« ma créatine » finds « Créatine »), ignoring
    /// case and accents. A name of two letters or fewer (« D », « B6 ») is searched only in that direction: otherwise almost
    /// any sentence would contain it. An empty search returns everything.
    public static func matching(_ query: String, in supplements: [Supplement]) -> [Supplement] {
        let needle = fold(query)
        guard !needle.isEmpty else { return supplements }
        return supplements.filter { supplement in
            let name = fold(supplement.name)
            guard !name.isEmpty else { return false }
            return name.contains(needle) || (name.count > 2 && needle.contains(name))
        }
    }

    /// The supplements a shortcut designates by identifier, archived ones included: a shortcut saved before archiving
    /// resolves, and then says the supplement is no longer in Pulse.
    public static func entities(for identifiers: [UUID], in overview: SupplementOverview) -> [Supplement] {
        let wanted = Set(identifiers)
        return (overview.supplements + overview.archived).filter { wanted.contains($0.id) }
    }

    /// Before the intake: `nil` when the supplement is still in the list and can be checked, `.unknown` if it is archived or
    /// deleted (nothing is checked).
    public static func refusal(supplementID: UUID, in overview: SupplementOverview) -> Outcome? {
        overview.supplements.contains { $0.id == supplementID } ? nil : .unknown
    }

    /// `SupplementService.take` returns false for an intake already checked as for a vanished supplement: `known` tells them apart.
    public static func outcome(recorded: Bool, supplementID: UUID, known: [Supplement]) -> Outcome {
        if recorded { return .taken }
        return known.contains { $0.id == supplementID } ? .alreadyTaken : .unknown
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
