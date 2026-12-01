import Foundation
import PulseDomain

/// Un bloc du fractionné tel qu'il est couru : son rang dans `IntervalWorkout.blocks`, son début et, une fois terminé, sa fin,
/// en temps en mouvement et en distance cumulée.
public struct IntervalSpan: Sendable, Equatable {
    public var index: Int
    public var block: IntervalBlock
    public var startSeconds: Double
    public var startMeters: Double
    /// `nil` tant que le bloc est en cours.
    public var endSeconds: Double?
    public var endMeters: Double?

    public init(index: Int, block: IntervalBlock, startSeconds: Double, startMeters: Double, endSeconds: Double? = nil,
                endMeters: Double? = nil) {
        self.index = index
        self.block = block
        self.startSeconds = startSeconds
        self.startMeters = startMeters
        self.endSeconds = endSeconds
        self.endMeters = endMeters
    }
}

/// Où en est un fractionné à un instant de la course : les blocs déjà courus, celui en cours (`nil` une fois terminé) et la
/// distance à cet instant.
public struct IntervalProgress: Sendable, Equatable {
    public var blocks: [IntervalBlock]
    public var repetitions: Int
    /// Les blocs commencés, dans l'ordre ; le dernier est ouvert tant que le fractionné n'est pas terminé.
    public var spans: [IntervalSpan]
    /// La distance cumulée à l'instant du calcul ; 0 sans point.
    public var distanceMeters: Double
    /// Faux sans aucun point retenu : la distance d'un bloc n'est pas connue.
    public var hasDistance: Bool
    /// L'instant en mouvement du calcul.
    public var lastSeconds: Double

    public var blockCount: Int { blocks.count }

    /// Le bloc en cours ; `nil` une fois le dernier bloc terminé.
    public var current: IntervalSpan? {
        spans.last.flatMap { $0.endSeconds == nil ? $0 : nil }
    }

    public var isFinished: Bool { current == nil }

    /// Le bloc qui suit celui en cours ; `nil` pour le dernier bloc ou une fois terminé.
    public var next: IntervalBlock? {
        guard let current, blocks.indices.contains(current.index + 1) else { return nil }
        return blocks[current.index + 1]
    }

    /// La distance couverte dans `span` : jusqu'à sa fin, ou jusqu'à maintenant pour le bloc en cours.
    public func coveredMeters(of span: IntervalSpan) -> Double {
        max(0, (span.endMeters ?? distanceMeters) - span.startMeters)
    }

    /// Ce qu'il reste du bloc en cours s'il se mesure en distance ; `nil` sans distance connue ou pour un bloc en temps.
    public var remainingMeters: Double? {
        guard let current, case .meters(let meters) = current.block.length, hasDistance else { return nil }
        return max(0, Double(meters) - coveredMeters(of: current))
    }

    /// Ce qu'il reste du bloc en cours à l'instant en mouvement `movingSeconds`, s'il se mesure en temps.
    public func remainingSeconds(at movingSeconds: Double) -> Double? {
        guard let current, case .seconds(let seconds) = current.block.length else { return nil }
        return max(0, current.startSeconds + Double(seconds) - movingSeconds)
    }

    /// Les efforts commencés, l'effort en cours compris, avec leur temps et leur distance (`nil` sans distance).
    public func efforts(hasDistance: Bool) -> [RunIntervalEffort] {
        spans.filter { $0.block.kind == .effort }.compactMap { span in
            let end = span.endSeconds ?? lastSeconds
            guard end > span.startSeconds else { return nil }
            return RunIntervalEffort(repetition: span.block.repetition, seconds: end - span.startSeconds,
                                     distanceMeters: hasDistance ? coveredMeters(of: span) : nil)
        }
    }

    /// L'allure de l'effort qui vient de finir, juste avant le bloc en cours (ou en dernier, une fois terminé) ; `nil` si ce
    /// n'était pas un effort ou sans distance.
    public var finishedEffortPace: Int? {
        let finished = current == nil ? spans.last : spans.dropLast().last
        guard hasDistance, let last = finished, last.block.kind == .effort, let end = last.endSeconds else { return nil }
        return RunIntervalEffort(repetition: last.block.repetition, seconds: end - last.startSeconds,
                                 distanceMeters: coveredMeters(of: last)).paceSecondsPerKm
    }
}

/// Fait avancer un fractionné bloc par bloc. Pur calcul : le bloc en cours ne dépend que du fractionné, des points (temps en
/// mouvement et distance cumulée), des gestes « Bloc suivant » (chacun avec son bloc) et du temps en mouvement. Il se recalcule
/// donc à l'identique après un crash, depuis le brouillon, et une pause le fige, puisque ni le temps en mouvement ni la distance
/// n'avancent.
public enum IntervalTimeline {
    /// Un bloc en temps se termine à sa durée ; un bloc en distance quand la distance cumulée atteint son début plus sa longueur
    /// (instant interpolé entre deux points) ; l'un comme l'autre au premier geste « Bloc suivant » qui le vise, fait après son
    /// début et avant sa fin. Un bloc se termine à l'instant où sa fin est atteinte : le suivant commence là.
    public static func progress(of workout: IntervalWorkout, samples: [RunSegmentSample], skips: [RunIntervalSkip],
                                movingSeconds: Double) -> IntervalProgress {
        let blocks = workout.blocks
        let distance = DistanceTimeline(samples: samples)
        var spans: [IntervalSpan] = []
        var start = 0.0
        for (index, block) in blocks.enumerated() {
            let startMeters = distance.meters(at: start)
            let natural: Double? = switch block.length {
            case .seconds(let seconds): start + Double(seconds)
            case .meters(let meters): distance.seconds(reaching: startMeters + Double(meters))
            }
            let skipped = skipEnd(of: index, start: start, natural: natural, skips: skips, movingSeconds: movingSeconds)
            guard let finished = skipped ?? natural, finished <= movingSeconds else {
                spans.append(IntervalSpan(index: index, block: block, startSeconds: start, startMeters: startMeters))
                break
            }
            spans.append(IntervalSpan(index: index, block: block, startSeconds: start, startMeters: startMeters,
                                      endSeconds: finished, endMeters: distance.meters(at: finished)))
            start = finished
        }
        return IntervalProgress(blocks: blocks, repetitions: workout.clamped.repetitions, spans: spans,
                                distanceMeters: distance.meters(at: movingSeconds), hasDistance: !samples.isEmpty,
                                lastSeconds: movingSeconds)
    }

    /// L'instant du premier geste qui termine le bloc `index`, commencé à `start` et fini de lui-même à `natural` (`nil` tant que
    /// sa distance n'est pas couverte) ; `nil` sans geste pour lui. Un geste ne compte que fait après le début du bloc et avant
    /// sa fin : touché juste après la fin d'un bloc (écran en retard d'une seconde, point GPS horodaté avant le geste), il ne
    /// termine pas le bloc suivant. Un geste sans bloc, d'un ancien brouillon, vise le bloc en cours à son instant.
    private static func skipEnd(of index: Int, start: Double, natural: Double?, skips: [RunIntervalSkip],
                                movingSeconds: Double) -> Double? {
        skips.filter { skip in
            (skip.blockIndex ?? index) == index && skip.seconds > start && skip.seconds <= movingSeconds
                && skip.seconds < (natural ?? .infinity)
        }.map(\.seconds).min()
    }
}

/// La distance cumulée en fonction du temps en mouvement, interpolée entre les points retenus.
private struct DistanceTimeline {
    let samples: [RunSegmentSample]

    /// La distance à l'instant `seconds` : 0 avant le premier point, la dernière distance après le dernier.
    func meters(at seconds: Double) -> Double {
        guard let upper = samples.firstIndex(where: { $0.seconds >= seconds }) else { return samples.last?.meters ?? 0 }
        guard upper > 0 else { return samples[upper].seconds == seconds ? samples[upper].meters : 0 }
        let low = samples[upper - 1]
        let high = samples[upper]
        guard high.seconds > low.seconds else { return high.meters }
        return low.meters + (seconds - low.seconds) / (high.seconds - low.seconds) * (high.meters - low.meters)
    }

    /// L'instant où la distance atteint `meters` ; `nil` si elle n'y est pas encore.
    func seconds(reaching meters: Double) -> Double? {
        guard let upper = samples.firstIndex(where: { $0.meters >= meters }) else { return nil }
        guard upper > 0 else { return samples[upper].seconds }
        let low = samples[upper - 1]
        let high = samples[upper]
        guard high.meters > low.meters else { return high.seconds }
        return low.seconds + (meters - low.meters) / (high.meters - low.meters) * (high.seconds - low.seconds)
    }
}
