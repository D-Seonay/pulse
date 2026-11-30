import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Une pastille d'un record récent : un autre critère battu dans la même séance, ou des paliers de répétitions qui se suivent et
/// sont battus avec la même charge (« à 1, 3 et 5 reps 65 kg »).
public enum RecordPill: Sendable, Equatable {
    case criterion(BeatenCriterion)
    case tiers([Int], weightKg: Double)

    /// Le critère d'une pastille simple ; `nil` pour des paliers regroupés.
    public var criterion: BeatenCriterion? {
        if case .criterion(let beaten) = self { return beaten }
        return nil
    }
}

/// Un record récent : un exercice dans une séance, son critère principal battu (le premier dans l'ordre de `RecordCriterion`)
/// avec son gain, et les autres critères battus en pastilles.
public struct RecentRecordLine: Sendable, Equatable, Identifiable {
    public var exercise: ExerciseReference
    public var name: String
    public var sessionID: UUID
    public var date: Date
    /// Le genre de charge de l'exercice, pour écrire le lest (« +10 kg ») ou l'assistance (« −20 kg »).
    public var loadKind: LoadKind
    public var main: BeatenCriterion
    public var pills: [RecordPill]

    public var id: String { "\(sessionID.uuidString)-\(exercise)" }

    public init(exercise: ExerciseReference, name: String, sessionID: UUID, date: Date, loadKind: LoadKind, main: BeatenCriterion,
                pills: [RecordPill]) {
        self.exercise = exercise
        self.name = name
        self.sessionID = sessionID
        self.date = date
        self.loadKind = loadKind
        self.main = main
        self.pills = pills
    }
}

/// Les records récents d'un jour (le début du jour de leur séance).
public struct RecentRecordDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var lines: [RecentRecordLine]

    public var id: Date { date }

    public init(date: Date, lines: [RecentRecordLine]) {
        self.date = date
        self.lines = lines
    }
}

/// Les records battus récemment (Overload, `SPEC.md` §7.6), du plus récent au plus ancien, depuis les records séance par séance
/// de `RecordBook`. Ils ignorent la période, comme les autres records.
public enum RecentRecords {
    public static let maximumLines = 10

    /// Les `maximumLines` lignes les plus récentes, groupées par jour ; dans un jour, la séance la plus récente d'abord, et dans
    /// une séance l'ordre des exercices.
    static func days(from entries: [SessionRecords], directory: ExerciseDirectory, calendar: Calendar) -> [RecentRecordDay] {
        let ordered = entries.enumerated()
            .sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }
            .map(\.element)
        var days: [RecentRecordDay] = []
        for entry in ordered.prefix(maximumLines) {
            guard let main = entry.beaten.first else { continue }
            let line = RecentRecordLine(
                exercise: entry.exercise, name: directory.name(of: entry.exercise, fallback: entry.exerciseName),
                sessionID: entry.sessionID, date: entry.date, loadKind: directory.loadKind(of: entry.exercise), main: main,
                pills: pills(of: Array(entry.beaten.dropFirst())))
            let day = calendar.startOfDay(for: entry.date)
            if days.last?.date == day {
                days[days.count - 1].lines.append(line)
            } else {
                days.append(RecentRecordDay(date: day, lines: [line]))
            }
        }
        return days
    }

    /// Les critères en pastilles, dans leur ordre ; les paliers voisins dans `RecordBook.repTiers` battus avec la même charge
    /// n'en font qu'une.
    public static func pills(of beaten: [BeatenCriterion]) -> [RecordPill] {
        var pills: [RecordPill] = []
        var lastTier: Int?
        for criterion in beaten {
            guard case .weightAtReps(let reps) = criterion.criterion else {
                pills.append(.criterion(criterion))
                lastTier = nil
                continue
            }
            if let lastTier, case .tiers(let tiers, let weight) = pills.last, weight == criterion.value,
               isNext(reps, after: lastTier) {
                pills[pills.count - 1] = .tiers(tiers + [reps], weightKg: weight)
            } else {
                pills.append(.tiers([reps], weightKg: criterion.value))
            }
            lastTier = reps
        }
        return pills
    }

    private static func isNext(_ tier: Int, after previous: Int) -> Bool {
        guard let index = RecordBook.repTiers.firstIndex(of: previous) else { return false }
        return RecordBook.repTiers.indices.contains(index + 1) && RecordBook.repTiers[index + 1] == tier
    }
}
