import PulseDesignSystem
import PulseServices

/// A discipline of the weekly load. No color or gray level: each has its ink pattern, in the bars
/// as in the legend.
enum LoadDiscipline: CaseIterable, Hashable {
    case strength
    case run
    case ride
    case activity

    var name: String {
        switch self {
        case .strength: StatsText.strengthName
        case .run: StatsText.runName
        case .ride: StatsText.rideName
        case .activity: StatsText.activityName
        }
    }

    var pattern: InkPattern {
        switch self {
        case .strength: .solid
        case .run: .dots
        case .ride: .hatch
        case .activity: .outline
        }
    }
}

/// A slice of a load bar: its discipline and its bounds, in load (minutes × RPE).
struct LoadBarLayer: Identifiable, Equatable {
    let discipline: LoadDiscipline
    let start: Double
    let end: Double

    var id: LoadDiscipline { discipline }
}

/// The slicing of the Stats load bars.
enum LoadBarLayers {
    /// The four slices of a bar, from bottom to top: strength, run, bike, activities. A discipline without load keeps an empty slice
    /// in its place: the chart mark exists, nothing is drawn.
    static func marks(of bar: LoadBar) -> [LoadBarLayer] {
        var bottom = 0.0
        let slices = [(LoadDiscipline.strength, bar.strength), (.run, bar.run), (.ride, bar.ride), (.activity, bar.activity)]
        return slices.map { discipline, value in
            let top = bottom + (value.isFinite ? max(value, 0) : 0)
            defer { bottom = top }
            return LoadBarLayer(discipline: discipline, start: bottom, end: top)
        }
    }

    /// The slices to draw: those that have a load.
    static func layers(of bar: LoadBar) -> [LoadBarLayer] {
        marks(of: bar).filter { $0.end > $0.start }
    }

    /// The disciplines of the legend: those that have a slice drawn over the period, in slice order. A
    /// period without a run does not announce a « Course » pattern (like the sleep legend, `SleepChartLayers.legend`).
    static func legend(of bars: [LoadBar]) -> [LoadDiscipline] {
        let drawn = Set(bars.flatMap { layers(of: $0).map(\.discipline) })
        return LoadDiscipline.allCases.filter(drawn.contains)
    }
}
