import PulseDesignSystem
import PulseServices

/// Une discipline de la charge par semaine. Aucune couleur ni niveau de gris : chacune a son motif à l'encre, dans les barres
/// comme dans la légende.
enum LoadDiscipline: CaseIterable, Hashable {
    case strength
    case run
    case ride

    var name: String {
        switch self {
        case .strength: StatsText.strengthName
        case .run: StatsText.runName
        case .ride: StatsText.rideName
        }
    }

    var pattern: InkPattern {
        switch self {
        case .strength: .solid
        case .run: .dots
        case .ride: .hatch
        }
    }
}

/// Une tranche d'une barre de charge : sa discipline et ses bornes, en charge (minutes × RPE).
struct LoadBarLayer: Identifiable, Equatable {
    let discipline: LoadDiscipline
    let start: Double
    let end: Double

    var id: LoadDiscipline { discipline }
}

/// Le découpage des barres de charge de Stats.
enum LoadBarLayers {
    /// Les trois tranches d'une barre, de bas en haut : musculation, course, vélo. Une discipline sans charge garde une tranche
    /// vide à sa place : la marque du graphique existe, rien ne se dessine.
    static func marks(of bar: LoadBar) -> [LoadBarLayer] {
        var bottom = 0.0
        return [(LoadDiscipline.strength, bar.strength), (.run, bar.run), (.ride, bar.ride)].map { discipline, value in
            let top = bottom + (value.isFinite ? max(value, 0) : 0)
            defer { bottom = top }
            return LoadBarLayer(discipline: discipline, start: bottom, end: top)
        }
    }

    /// Les tranches à dessiner : celles qui ont une charge.
    static func layers(of bar: LoadBar) -> [LoadBarLayer] {
        marks(of: bar).filter { $0.end > $0.start }
    }

    /// Les disciplines de la légende : celles qui ont une tranche dessinée sur la période, dans l'ordre des tranches. Une
    /// période sans course n'annonce pas de motif « Course » (comme la légende du sommeil, `SleepChartLayers.legend`).
    static func legend(of bars: [LoadBar]) -> [LoadDiscipline] {
        let drawn = Set(bars.flatMap { layers(of: $0).map(\.discipline) })
        return LoadDiscipline.allCases.filter(drawn.contains)
    }
}
