import Foundation

/// Ce que l'utilisateur note de sa soirée, en un tap : ce qui peut peser sur la nuit et que la montre ne voit pas (issue #139).
/// Le catalogue est fixe ; l'ordre des cas est celui de l'affichage. Une valeur inconnue (version plus récente de l'app sur un
/// autre appareil) est ignorée à la lecture.
public enum JournalTag: String, Sendable, Codable, CaseIterable, Identifiable {
    case alcohol
    case stress
    case lateMeal
    case lateCaffeine
    case lateScreen
    case sick
    case travel
    case nap
    case soreness
    case disturbedNight
    /// « Rien de particulier » : une soirée notée sans rien de marquant (issue #143). Exclusif des autres tags ; il sert de
    /// référence aux écarts, sans écart à lui.
    case nothing

    public var id: String { rawValue }

    /// Les tags qui décrivent quelque chose : tous sauf `nothing`.
    public static var notable: [JournalTag] { allCases.filter { $0 != .nothing } }

    /// `next` rendu cohérent : `nothing` qui vient d'être choisi retire les autres ; un autre tag choisi retire `nothing`.
    public static func exclusive(_ next: Set<JournalTag>, previous: Set<JournalTag>) -> Set<JournalTag> {
        guard next.contains(.nothing) else { return next }
        if !previous.contains(.nothing) { return [.nothing] }
        let others = next.subtracting([.nothing])
        return others.isEmpty ? next : others
    }

    /// Les tags lus de valeurs brutes, sans doublon ni valeur inconnue, dans l'ordre du catalogue.
    public static func ordered(_ raw: some Sequence<String>) -> [JournalTag] {
        let known = Set(raw.compactMap(JournalTag.init(rawValue:)))
        return allCases.filter(known.contains)
    }
}

/// Le journal d'un jour civil : les tags de la soirée et une note libre courte. `day` est le jour de la soirée (minuit local) :
/// les tags d'hier soir pèsent sur le score de ce matin, le jour suivant.
public struct JournalEntry: Sendable, Equatable, Codable, Identifiable {
    /// La note est tronquée à cette longueur à l'enregistrement : un mot sur la journée, pas un journal intime.
    public static let noteLimit = 280

    public var id: UUID
    public var day: Date
    public var tags: [JournalTag]
    public var note: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), day: Date, tags: [JournalTag] = [], note: String? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.day = day
        self.tags = JournalTag.ordered(tags.map(\.rawValue))
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Vrai sans tag ni note : rien à garder.
    public var isEmpty: Bool {
        tags.isEmpty && (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    /// La note sans espaces autour, coupée à `noteLimit` caractères ; `nil` si elle est vide.
    public static func cleanedNote(_ note: String?) -> String? {
        guard let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(noteLimit))
    }
}
