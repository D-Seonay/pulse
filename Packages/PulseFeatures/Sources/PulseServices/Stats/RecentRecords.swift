import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A pill of a recent record: another criterion beaten in the same session, or consecutive rep tiers beaten with the same load
/// (« à 1, 3 et 5 reps 65 kg »).
public enum RecordPill: Sendable, Equatable {
    case criterion(BeatenCriterion)
    case tiers([Int], weightKg: Double)

    /// The criterion of a simple pill; `nil` for grouped tiers.
    public var criterion: BeatenCriterion? {
        if case .criterion(let beaten) = self { return beaten }
        return nil
    }
}

/// A recent record: an exercise in a session, its main criterion beaten (the first in the order of `RecordCriterion`) with its
/// gain, and the other beaten criteria as pills.
public struct RecentRecordLine: Sendable, Equatable, Identifiable {
    public var exercise: ExerciseReference
    public var name: String
    public var sessionID: UUID
    public var date: Date
    /// The exercise's load kind, to write the added weight (« +10 kg ») or the assistance (« −20 kg »).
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

/// The recent records of a day (the start of the day of their session).
public struct RecentRecordDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var lines: [RecentRecordLine]

    public var id: Date { date }

    public init(date: Date, lines: [RecentRecordLine]) {
        self.date = date
        self.lines = lines
    }
}

/// The recently beaten records (Overload, `SPEC.md` §7.6), from the most recent to the oldest, from the session-by-session
/// records of `RecordBook`. They ignore the period, like the other records.
public enum RecentRecords {
    public static let maximumLines = 10

    /// The `maximumLines` most recent lines, grouped by day; within a day, the most recent session first, and within a session the
    /// order of the exercises.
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

    /// The criteria as pills, in their order; the neighboring tiers in `RecordBook.repTiers` beaten with the same load make only
    /// one.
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
