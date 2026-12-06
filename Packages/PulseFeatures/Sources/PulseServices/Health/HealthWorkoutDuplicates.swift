import Foundation
import PulseDomain

/// Un entraînement écrit dans Apple Santé par deux apps (#198) : une sortie Garmin que Garmin Connect et Strava y écrivent
/// chacune a deux identifiants Apple Santé, et l'import par identifiant en faisait deux séances (charge, compte de la semaine et
/// règles anti-interférence doublés). Un seul des deux est gardé.
///
/// Deux entraînements sont le même quand ils sont de sources différentes, de même type (course, vélo, ou même famille pour les
/// autres), et que leur temps commun couvre au moins la moitié du plus court : la règle de `RunDuplicates`. Le choix est prudent :
/// - deux vraies séances, même rapprochées, ne se chevauchent pas : un échauffement puis la sortie restent deux séances ;
/// - une même source n'écrit pas deux fois la même séance : ses entraînements ne fusionnent jamais entre eux ;
/// - une source inconnue ne fusionne avec rien ;
/// - un entraînement dont la séance porte une saisie de l'utilisateur (`isProtected`) n'est jamais retiré.
enum HealthWorkoutDuplicates {
    /// Part de la durée du plus court des deux entraînements que le temps commun doit couvrir.
    static let minimumOverlap = RunDuplicates.minimumOverlap

    /// Les entraînements à garder, dans l'ordre reçu. Parmi des doubles reste celui qui porte la distance et la fréquence
    /// cardiaque, puis le plus long, puis le plus tôt commencé : le choix ne dépend pas de l'ordre de lecture. Un entraînement
    /// n'est retiré que face à un entraînement gardé : une chaîne A–B–C où A et C ne se chevauchent pas garde A et C.
    static func resolve(_ samples: [CachedHealthSample],
                        isProtected: (CachedHealthSample) -> Bool = { _ in false }) -> [CachedHealthSample] {
        guard samples.count > 1 else { return samples }
        let protected = Set(samples.filter(isProtected).map(\.id))
        var kept: [CachedHealthSample] = []
        for sample in samples.sorted(by: { isPreferred($0, over: $1, protected: protected) }) {
            if protected.contains(sample.id) || !kept.contains(where: { isSameWorkout(sample, $0) }) {
                kept.append(sample)
            }
        }
        let keptIDs = Set(kept.map(\.id))
        return samples.filter { keptIDs.contains($0.id) }
    }

    static func isSameWorkout(_ lhs: CachedHealthSample, _ rhs: CachedHealthSample) -> Bool {
        guard lhs.kind == rhs.kind, lhs.kind != .otherWorkout || lhs.value == rhs.value,
              let left = lhs.sourceBundleID, let right = rhs.sourceBundleID, left != right else { return false }
        let shortest = min(lhs.end.timeIntervalSince(lhs.start), rhs.end.timeIntervalSince(rhs.start))
        guard shortest > 0 else { return false }
        let common = min(lhs.end, rhs.end).timeIntervalSince(max(lhs.start, rhs.start))
        return common > 0 && common >= shortest * minimumOverlap
    }

    private static func isPreferred(_ lhs: CachedHealthSample, over rhs: CachedHealthSample, protected: Set<UUID>) -> Bool {
        let lhsProtected = protected.contains(lhs.id), rhsProtected = protected.contains(rhs.id)
        if lhsProtected != rhsProtected { return lhsProtected }
        if richness(lhs) != richness(rhs) { return richness(lhs) > richness(rhs) }
        let lhsDuration = lhs.end.timeIntervalSince(lhs.start), rhsDuration = rhs.end.timeIntervalSince(rhs.start)
        if lhsDuration != rhsDuration { return lhsDuration > rhsDuration }
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        return (lhs.healthKitUUID ?? lhs.id.uuidString) < (rhs.healthKitUUID ?? rhs.id.uuidString)
    }

    /// Ce que l'entraînement porte : la distance et la fréquence cardiaque moyenne, un point chacune.
    private static func richness(_ sample: CachedHealthSample) -> Int {
        ((sample.distanceMeters ?? 0) > 0 ? 1 : 0) + (sample.averageHeartRate != nil ? 1 : 0)
    }
}
