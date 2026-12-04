import Foundation

/// Un instant d'une course : le temps écoulé depuis le départ et la distance cumulée à cet instant.
public struct RunSegmentSample: Sendable, Equatable {
    /// En secondes depuis le départ (en mouvement quand les pauses sont connues).
    public var seconds: Double
    /// Distance cumulée, en mètres ; ne décroît jamais.
    public var meters: Double

    public init(seconds: Double, meters: Double) {
        self.seconds = seconds
        self.meters = meters
    }
}

/// La distance couverte entre deux instants, telle qu'Apple Santé l'enregistre pendant une course (un échantillon toutes les
/// quelques secondes sur une montre).
public struct RunDistanceSample: Sendable, Equatable {
    public var start: Date
    public var end: Date
    /// En mètres.
    public var meters: Double

    public init(start: Date, end: Date, meters: Double) {
        self.start = start
        self.end = end
        self.meters = meters
    }
}

/// Le meilleur segment continu d'une course : la fenêtre glissante la plus rapide sur une distance donnée (5 km dans une sortie
/// de 12 km, par exemple). Pur calcul, sur une suite d'instants (temps, distance cumulée).
public enum RunSegments {
    /// Le temps le plus court, en secondes, pour couvrir `distance` mètres d'un seul tenant ; `nil` si la course est plus courte.
    ///
    /// Entre deux instants, la distance avance à vitesse constante : un bord de fenêtre qui tombe entre deux instants est
    /// interpolé. Avec une distance linéaire par morceaux, la fenêtre la plus rapide a toujours un bord sur un instant : on essaie
    /// donc chaque instant comme début, puis comme fin, en deux passes linéaires. Les instants doivent être rangés par temps.
    public static func fastest(meters distance: Double, in samples: [RunSegmentSample]) -> Double? {
        guard distance > 0, let first = samples.first, let last = samples.last,
              last.meters - first.meters >= distance else { return nil }
        var best = Double.infinity

        // Fenêtres qui commencent sur un instant : la fin est le premier moment où la distance atteint la cible.
        var end = 0
        for start in samples.indices {
            let target = samples[start].meters + distance
            guard target <= last.meters else { break }
            end = max(end, start)
            while samples[end].meters < target { end += 1 }
            let reached = time(at: target, from: samples[end - 1], to: samples[end])
            best = min(best, reached - samples[start].seconds)
        }

        // Fenêtres qui finissent sur un instant : le début est le dernier moment où la distance valait encore la cible.
        var start = 0
        for end in samples.indices {
            let target = samples[end].meters - distance
            guard target >= first.meters else { continue }
            while start + 1 < end, samples[start + 1].meters <= target { start += 1 }
            let left = time(at: target, from: samples[start], to: samples[start + 1])
            best = min(best, samples[end].seconds - left)
        }
        return best.isFinite ? best : nil
    }

    /// L'instant où la distance vaut `meters`, entre deux instants qui l'encadrent (`lower.meters <= meters <= upper.meters`).
    private static func time(at meters: Double, from lower: RunSegmentSample, to upper: RunSegmentSample) -> Double {
        let span = upper.meters - lower.meters
        guard span > 0 else { return upper.seconds }
        return lower.seconds + (meters - lower.meters) / span * (upper.seconds - lower.seconds)
    }

    /// Les instants d'un tracé enregistré : le temps depuis le premier point et la distance cumulée (haversine) point à point.
    /// La relecture ne doit jamais rendre un segment plus rapide que la réalité :
    /// - un pas plus rapide que `maxSpeed` (m/s) ne compte pas en distance : c'est un saut par-dessus une pause (en bus, en
    ///   voiture) ou un point aberrant ;
    /// - `totalMeters`, s'il est connu et plus court que le tracé, raccourcit la distance à celle de la séance (la distance
    ///   parcourue pendant une pause n'y est pas) ; un tracé plus court que la séance n'est jamais rallongé.
    public static func samples(from points: [RunTrackPoint], totalMeters: Double? = nil,
                               maxSpeed: Double = .infinity) -> [RunSegmentSample] {
        guard let origin = points.first?.timestamp else { return [] }
        var cumulative = 0.0
        var raw: [RunSegmentSample] = []
        raw.reserveCapacity(points.count)
        for (index, point) in points.enumerated() {
            if index > 0 {
                let step = meters(from: points[index - 1], to: point)
                let elapsed = point.timestamp.timeIntervalSince(points[index - 1].timestamp)
                if elapsed > 0, step / elapsed <= maxSpeed { cumulative += step }
            }
            raw.append(RunSegmentSample(seconds: point.timestamp.timeIntervalSince(origin), meters: cumulative))
        }
        guard let total = totalMeters, total > 0, cumulative > total else { return raw }
        let scale = total / cumulative
        var scaled = raw.map { RunSegmentSample(seconds: $0.seconds, meters: $0.meters * scale) }
        // Raccourci, le dernier instant vaut exactement la distance de la séance : un arrondi ne la dépasse pas.
        scaled[scaled.count - 1].meters = total
        return scaled
    }

    private static let earthRadius = 6_371_000.0

    /// Les instants d'une course lue dans Apple Santé, depuis ses échantillons de distance : le temps depuis le début du premier
    /// échantillon et la distance cumulée. Comme pour un tracé, la relecture ne rend jamais un segment plus rapide que la réalité :
    /// - entre deux échantillons (une pause), la distance ne bouge pas mais le temps passe ;
    /// - un échantillon qui chevauche le précédent (doublon d'une autre source) est écarté, comme un échantillon plus rapide que
    ///   `maxSpeed` (m/s), sans durée ou sans distance positive.
    public static func samples(from distances: [RunDistanceSample], maxSpeed: Double = .infinity) -> [RunSegmentSample] {
        let sorted = distances.sorted { $0.start != $1.start ? $0.start < $1.start : $0.end < $1.end }
        var origin: Date?
        var lastEnd: Date?
        var cumulative = 0.0
        var result: [RunSegmentSample] = []
        result.reserveCapacity(sorted.count * 2)
        for sample in sorted {
            let elapsed = sample.end.timeIntervalSince(sample.start)
            guard elapsed > 0, sample.meters > 0, sample.meters / elapsed <= maxSpeed else { continue }
            if let lastEnd, sample.start < lastEnd { continue }
            let first = origin ?? sample.start
            origin = first
            // Le début de l'échantillon ouvre un nouvel instant, sauf s'il suit le précédent sans écart.
            if sample.start != lastEnd {
                result.append(RunSegmentSample(seconds: sample.start.timeIntervalSince(first), meters: cumulative))
            }
            cumulative += sample.meters
            result.append(RunSegmentSample(seconds: sample.end.timeIntervalSince(first), meters: cumulative))
            lastEnd = sample.end
        }
        return result
    }

    /// Distance haversine entre deux points, en mètres.
    static func meters(from origin: RunTrackPoint, to target: RunTrackPoint) -> Double {
        let latA = origin.latitude * .pi / 180
        let latB = target.latitude * .pi / 180
        let deltaLat = latB - latA
        let deltaLon = (target.longitude - origin.longitude) * .pi / 180
        let haversine = sin(deltaLat / 2) * sin(deltaLat / 2) + cos(latA) * cos(latB) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(haversine)))
    }
}
