import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// What a sleep bar slice represents: a stage, or the old slicing of bars without stages. No color:
/// each slice has an ink pattern, that of the Night screen (`SleepStage.inkPattern`).
enum SleepLayerKind: Hashable {
    case stage(SleepStage)
    /// The deep of a bar without stages, filled like the deep of a bar with stages.
    case deepInk
    /// The rest of a bar without stages, in pale ink like time without a stage.
    case otherInk

    /// The order of the slices from bottom to top, and that of the legend.
    static let order: [SleepLayerKind] = [.stage(.deep), .stage(.core), .stage(.rem), .stage(.asleepUnspecified), .deepInk,
                                          .otherInk]

    var pattern: InkPattern {
        switch self {
        case let .stage(stage): stage.inkPattern
        case .deepInk: .solid
        case .otherInk: .faded
        }
    }
}

/// A slice of a sleep bar: what it represents and its bounds in hours.
struct SleepLayer: Identifiable, Equatable {
    let kind: SleepLayerKind
    let start: Double
    let end: Double

    var id: SleepLayerKind { kind }
    var pattern: InkPattern { kind.pattern }
}

/// The slicing of the Stats sleep bars and the legend that goes with it.
enum SleepChartLayers {
    /// The slices of a bar, from bottom to top, in hours. A bar with stages stacks deep, light, REM, no stage;
    /// a bar from before the stages keeps the old ink slicing: deep at the bottom, the rest above. A slice
    /// exists only if it lasts at least one minute once rounded, the threshold of the sentences spoken for each bar: a few
    /// seconds without a stage are not drawn and do not enter the legend.
    static func layers(of point: SleepPoint) -> [SleepLayer] {
        let total = point.asleepMinutes / 60
        guard point.hasStages else {
            let deep = min(max(point.deepMinutes ?? 0, 0), point.asleepMinutes) / 60
            return [SleepLayer(kind: .deepInk, start: 0, end: deep), SleepLayer(kind: .otherInk, start: deep, end: total)]
                .filter(lastsAMinute)
        }
        let stages: [(SleepStage, Double?)] = [(.deep, point.deepMinutes), (.core, point.coreMinutes), (.rem, point.remMinutes),
                                               (.asleepUnspecified, point.unspecifiedMinutes)]
        var bottom = 0.0
        return stages.compactMap { stage, minutes in
            guard let minutes, minutes.rounded() > 0 else { return nil }
            let top = min(bottom + minutes / 60, total)
            defer { bottom = top }
            let layer = SleepLayer(kind: .stage(stage), start: bottom, end: top)
            return lastsAMinute(layer) ? layer : nil
        }
    }

    /// The slices to put in the chart: those of `layers(of:)`, or an empty slice when the bar has none (a
    /// night at 0 min). It is not visible and does not enter the legend, but keeps one element for this point in VoiceOver, which
    /// the summary can cite (« nuit la plus courte 0 minute »).
    static func marks(of point: SleepPoint) -> [SleepLayer] {
        let layers = layers(of: point)
        return layers.isEmpty ? [SleepLayer(kind: .otherInk, start: 0, end: 0)] : layers
    }

    /// True if the slice lasts at least one minute once rounded.
    private static func lastsAMinute(_ layer: SleepLayer) -> Bool {
        ((layer.end - layer.start) * 60).rounded() > 0
    }

    /// The legend names exactly the slices drawn over the displayed period: an entry appears only if at least one
    /// bar draws a non-empty slice of it, in stacking order. A bar with stages that has no REM therefore does not add
    /// « Paradoxal ». A pattern appears only once: the deep of a bar without stages, filled too, goes
    /// under « Profond », and its rest in pale ink under « Sans phase » when that entry already exists.
    static func legend(of points: [SleepPoint]) -> [(label: String, pattern: InkPattern)] {
        let drawn = Set(points.flatMap { layers(of: $0).map(\.kind) })
        var patterns: Set<InkPattern> = []
        return SleepLayerKind.order.filter(drawn.contains).compactMap { kind in
            patterns.insert(kind.pattern).inserted ? (label(of: kind), kind.pattern) : nil
        }
    }

    private static func label(of kind: SleepLayerKind) -> String {
        switch kind {
        case .stage(.asleepUnspecified): String(localized: "Sans phase", bundle: .module)
        case let .stage(stage): stage.displayName
        case .deepInk: String(localized: "Profond", bundle: .module)
        case .otherInk: String(localized: "Autres phases", bundle: .module)
        }
    }
}
