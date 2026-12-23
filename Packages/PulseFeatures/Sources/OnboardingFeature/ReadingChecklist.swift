import Foundation
import PulseDomain

/// The lines shown while Pulse reads the last nights from Apple Health: one per signal, in the order `NightHistory.refresh`
/// reads them, then this morning's score. A line is ticked once the reported progress shows its signal has been read.
enum ReadingChecklist {
    struct Item: Equatable, Identifiable {
        let id: String
        let title: String
        /// The reading progress (0…1) at which the line is ticked.
        let threshold: Double
    }

    /// `NightHistory.refresh` reports `(index + 1) / (signals + 1)` after each signal and 1 once the nights are built:
    /// the thresholds follow the same steps.
    static var items: [Item] {
        let signals = NightSignal.allCases
        let steps = Double(signals.count + 1)
        let reads = signals.enumerated().map { index, signal in
            Item(id: signal.rawValue, title: title(of: signal), threshold: Double(index + 1) / steps)
        }
        let score = Item(id: "score", title: String(localized: "Ta récupération ce matin", bundle: .module), threshold: 1)
        return reads + [score]
    }

    /// How many lines, from the top, are ticked at `progress`.
    static func doneCount(progress: Double) -> Int {
        // A tolerance keeps a step reported as exactly its threshold from missing it by a rounding error.
        items.prefix { progress + 1e-9 >= $0.threshold }.count
    }

    private static func title(of signal: NightSignal) -> String {
        switch signal {
        case .sdnn: String(localized: "Variabilité cardiaque", bundle: .module)
        case .restingHeartRate: String(localized: "Fréquence au repos", bundle: .module)
        case .sleep: String(localized: "Ton sommeil", bundle: .module)
        case .heartRate: String(localized: "Ton cœur pendant la nuit", bundle: .module)
        }
    }
}
