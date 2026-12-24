import Foundation
import PulseDomain

/// Slides the sessions of a template week to avoid the imposed rest days, and shortens a week to its first strength
/// routines.
public enum WeekLayoutArranger {
    /// The week of `program` where only its first `count` strength routines (in program order) remain.
    /// The other strength routines leave the week but stay in the program; runs do not move.
    /// A routine placed several times counts as one.
    ///
    /// The kept routines spread over the days strength occupied, from first to last: Full Body A Monday and B Friday, not
    /// Monday and Wednesday followed by four empty days. When a routine is placed several times, or a strength routine is
    /// not in the week, nothing is spread: the kept routines keep their days.
    public static func keeping(strengthDays count: Int, of program: Program) -> [UUID?] {
        let strength = program.days.filter { $0.kind == .strength }.sorted { $0.order < $1.order }.map(\.id)
        let kept = Array(strength.prefix(max(0, count)))
        let dropped = Set(strength.dropFirst(max(0, count)))
        var layout = program.weekLayout.map { id in id.flatMap { dropped.contains($0) ? nil : $0 } }
        let slots = program.weekLayout.indices.filter { index in program.weekLayout[index].map(strength.contains) ?? false }
        let placedOnce = Set(slots.compactMap { program.weekLayout[$0] }).count == slots.count
        guard !dropped.isEmpty, !kept.isEmpty, placedOnce, slots.count == strength.count else { return layout }
        for index in slots { layout[index] = nil }
        for (position, id) in kept.enumerated() {
            layout[slots[spread(position, of: kept.count, over: slots.count)]] = id
        }
        return layout
    }

    /// The rank, among `slots` days, of session `position` out of `count`: the first on the first day, the last on the last
    /// day, the others at regular intervals. A single session takes the first day.
    static func spread(_ position: Int, of count: Int, over slots: Int) -> Int {
        guard count > 1 else { return 0 }
        return Int((Double(position) * Double(slots - 1) / Double(count - 1)).rounded())
    }

    /// Goes through Monday → Sunday: each session takes the first free day not imposed as rest from its day on, wrapping
    /// around the week. With no place, it leaves the week.
    public static func arrange(_ layout: [UUID?], restWeekdays: [Weekday]) -> [UUID?] {
        let count = layout.count
        let restIndices = Set(restWeekdays.compactMap { Weekday.allCases.firstIndex(of: $0) })
        var arranged = [UUID?](repeating: nil, count: count)
        for (index, session) in layout.enumerated() {
            guard let session else { continue }
            let slot = (0..<count).lazy
                .map { (index + $0) % count }
                .first { arranged[$0] == nil && !restIndices.contains($0) }
            if let slot { arranged[slot] = session }
        }
        return arranged
    }
}
