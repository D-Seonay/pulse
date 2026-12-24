import Foundation

/// The markers of a superset: « A1 », « A2 », « A3 » for the members of the first group, « B1 », « B2 » for the next.
/// The letter follows the order of the groups in the session, the digit the place in the group; a lone exercise has none.
public enum SupersetLabel {
    /// The marker for each position of `groups` (each exercise's group, in order): only consecutive members of the same
    /// group, at least two, get one.
    public static func labels(for groups: [Int?]) -> [String?] {
        var labels = [String?](repeating: nil, count: groups.count)
        for (block, range) in blocks(for: groups).enumerated() {
            for position in range { labels[position] = "\(letter(block))\(position - range.lowerBound + 1)" }
        }
        return labels
    }

    /// The supersets of `groups`, in order: the positions of consecutive members of the same group, at least two.
    public static func blocks(for groups: [Int?]) -> [Range<Int>] {
        var blocks: [Range<Int>] = []
        var start = 0
        while start < groups.count {
            var end = start + 1
            while end < groups.count, groups[end] == groups[start] { end += 1 }
            if groups[start] != nil, end - start >= 2 { blocks.append(start..<end) }
            start = end
        }
        return blocks
    }

    /// « A » for the first group, « B » for the second…; after « Z », the group number.
    public static func letter(_ block: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return letters.indices.contains(block) ? String(letters[block]) : "\(block + 1)"
    }
}

/// An exercise's place in its superset: its marker, whether it opens or closes the group, and the exercises it chains.
public struct SupersetPlace: Equatable, Sendable {
    /// « A2 ».
    public let label: String
    /// True for the first member of the group.
    public let isFirst: Bool
    /// True for the last member of the group.
    public let isLast: Bool
    /// The names of the other members of the group, in session order.
    public let partners: [String]

    public init(label: String, isFirst: Bool, isLast: Bool, partners: [String]) {
        self.label = label
        self.isFirst = isFirst
        self.isLast = isLast
        self.partners = partners
    }
}

extension LiveSession {
    /// « A1 », « A2 », « A3 »: the marker of exercise `id` in its superset, in session order; `nil` outside a group.
    public func supersetLabel(of id: UUID) -> String? {
        supersetPlace(of: id)?.label
    }

    /// The place of exercise `id` in its superset; `nil` outside a group.
    public func supersetPlace(of id: UUID) -> SupersetPlace? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        let blocks = SupersetLabel.blocks(for: exercises.map(\.supersetGroup))
        guard let block = blocks.firstIndex(where: { $0.contains(index) }) else { return nil }
        let range = blocks[block]
        return SupersetPlace(label: "\(SupersetLabel.letter(block))\(index - range.lowerBound + 1)",
                             isFirst: index == range.lowerBound, isLast: index == range.upperBound - 1,
                             partners: range.filter { $0 != index }.map { exercises[$0].name })
    }
}
