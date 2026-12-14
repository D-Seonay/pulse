import Foundation

/// Les repères d'un super set : « A1 », « A2 », « A3 » pour les membres du premier groupe, « B1 », « B2 » pour le suivant.
/// La lettre suit l'ordre des groupes dans la séance, le chiffre la place dans le groupe ; un exercice seul n'en a pas.
public enum SupersetLabel {
    /// Le repère de chaque position de `groups` (le groupe de chaque exercice, dans l'ordre) : seuls les membres consécutifs
    /// d'un même groupe, au moins deux, en reçoivent un.
    public static func labels(for groups: [Int?]) -> [String?] {
        var labels = [String?](repeating: nil, count: groups.count)
        for (block, range) in blocks(for: groups).enumerated() {
            for position in range { labels[position] = "\(letter(block))\(position - range.lowerBound + 1)" }
        }
        return labels
    }

    /// Les super sets de `groups`, dans l'ordre : les positions des membres consécutifs d'un même groupe, au moins deux.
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

    /// « A » pour le premier groupe, « B » pour le deuxième… ; après « Z », le numéro du groupe.
    public static func letter(_ block: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return letters.indices.contains(block) ? String(letters[block]) : "\(block + 1)"
    }
}

/// La place d'un exercice dans son super set : son repère, s'il ouvre ou ferme le groupe, et les exercices qu'il enchaîne.
public struct SupersetPlace: Equatable, Sendable {
    /// « A2 ».
    public let label: String
    /// Vrai pour le premier membre du groupe.
    public let isFirst: Bool
    /// Vrai pour le dernier membre du groupe.
    public let isLast: Bool
    /// Les noms des autres membres du groupe, dans l'ordre de la séance.
    public let partners: [String]

    public init(label: String, isFirst: Bool, isLast: Bool, partners: [String]) {
        self.label = label
        self.isFirst = isFirst
        self.isLast = isLast
        self.partners = partners
    }
}

extension LiveSession {
    /// « A1 », « A2 », « A3 » : le repère de l'exercice `id` dans son super set, dans l'ordre de la séance ; `nil` hors groupe.
    public func supersetLabel(of id: UUID) -> String? {
        supersetPlace(of: id)?.label
    }

    /// La place de l'exercice `id` dans son super set ; `nil` hors groupe.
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
