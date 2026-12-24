import Foundation
import PulseDesignSystem
import PulseDomain

/// The session Live Activity texts (M4 spec §15.3), without ActivityKit: they come only from the title, the dates, the next
/// set and the set count already in the activity state (M4 spec §15.4).
public enum SessionActivityText {
    public static var restTitle: String { String(localized: "Repos", bundle: .module) }
    public static var nextSetTitle: String { String(localized: "Série suivante", bundle: .module) }

    public static var minus30Title: String { String(localized: "−30 s", bundle: .module) }
    public static var plus30Title: String { String(localized: "+30 s", bundle: .module) }
    public static var skipTitle: String { String(localized: "Passer", bundle: .module) }

    public static var minus30Label: String { String(localized: "Retirer 30 secondes de repos", bundle: .module) }
    public static var plus30Label: String { String(localized: "Ajouter 30 secondes de repos", bundle: .module) }
    public static var skipLabel: String { String(localized: "Passer le repos", bundle: .module) }

    public static var validateTitle: String { String(localized: "Valider", bundle: .module) }

    /// « Valider la série suivante : Développé couché à la barre, série 2, 70 kilos, 5 répétitions », spoken by VoiceOver on the
    /// « Valider » button: the next set is not read separately from the title.
    public static func validateLabel(nextSet: String?) -> String {
        guard let nextSet else { return String(localized: "Valider la série suivante", bundle: .module) }
        return String(localized: "Valider la série suivante : \(spokenNextSet(nextSet))", bundle: .module)
    }

    /// « 4 / 15 », like « Séries » at the top of the live session screen.
    public static func progressText(done: Int, planned: Int) -> String {
        "\(done) / \(planned)"
    }

    /// « 4 / 15 séries », under the progress bar of the Lock Screen and the expanded Dynamic Island.
    public static func progressCaption(done: Int, planned: Int) -> String {
        planned == 1 ? String(localized: "\(done) / 1 série", bundle: .module)
            : String(localized: "\(done) / \(planned) séries", bundle: .module)
    }

    /// « 4 séries faites sur 15 ».
    public static func progressSpoken(done: Int, planned: Int) -> String {
        done == 1 ? String(localized: "1 série faite sur \(planned)", bundle: .module)
            : String(localized: "\(done) séries faites sur \(planned)", bundle: .module)
    }

    /// What VoiceOver reads for the title, the progress and the next set of the activity. The time is not in it: the system
    /// timer carries it, and it stays accurate while the activity is displayed. With no planned set, progress is not spoken.
    public static func accessibilityLabel(title: String, isResting: Bool, nextSet: String?, doneSets: Int = 0,
                                          plannedSets: Int = 0) -> String {
        var parts = [isResting ? restTitle : String(localized: "Séance \(title)", bundle: .module)]
        if plannedSets > 0 {
            parts.append(progressSpoken(done: doneSets, planned: plannedSets))
        }
        if let nextSet {
            parts.append(String(localized: "série suivante : \(spokenNextSet(nextSet))", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    /// The next set as the app composes it (« Développé couché à la barre · série 2 · 70 kg × 5 »), spoken in full words:
    /// « Développé couché à la barre, série 2, 70 kilos, 5 répétitions ». The forms of the planned values: « 70 kg × 5 »,
    /// « +10 kg × 8 » (weighted), « −20 kg × 6 » (assisted), « 70 kg × 45 s », « 70 kg », « 8 rép. », « 30 s ». A piece that is not
    /// recognized stays as it is.
    public static func spokenNextSet(_ nextSet: String) -> String {
        nextSet.components(separatedBy: " · ").map(spokenValues).joined(separator: ", ")
    }

    private static func spokenValues(_ text: String) -> String {
        let sides = text.components(separatedBy: " × ")
        guard sides.count <= 2 else { return text }
        let spoken = sides.enumerated().map { index, side in index == 0 && sides.count == 2 ? spokenLoad(side) : spokenQuantity(side) }
        return spoken.contains(nil) ? text : spoken.compactMap { $0 }.joined(separator: ", ")
    }

    /// « 70 kg » gives « 70 kilos », « +10 kg » « plus 10 kilos », « −20 kg » « moins 20 kilos », « 135 lb » « 135 livres ».
    /// The spoken unit is that of the text, written by the app.
    private static func spokenLoad(_ text: String) -> String? {
        guard let match = text.wholeMatch(of: /([+−])?(\d+(?:[.,]\d+)?) (kg|lb)/),
              let value = Double(match.2.replacing(",", with: ".")),
              let unit = WeightUnit(rawValue: String(match.3)) else { return nil }
        let kilos = PulseSpoken.displayedWeight(value, units: PulseUnits(weightUnit: unit))
        switch match.1 {
        case "+": return String(localized: "plus \(kilos)", bundle: .module)
        case "−": return String(localized: "moins \(kilos)", bundle: .module)
        default: return kilos
        }
    }

    /// « 5 » or « 8 rép. » give reps, « 45 s » seconds, « 70 kg » kilos (load only).
    private static func spokenQuantity(_ text: String) -> String? {
        if let load = spokenLoad(text) { return load }
        if let match = text.wholeMatch(of: /(\d+) s/), let seconds = Int(match.1) {
            return PulseSpoken.duration(seconds: seconds)
        }
        if let match = text.wholeMatch(of: /(\d+)(?: rép\.)?/), let reps = Int(match.1) {
            return PulseSpoken.repetitions(reps)
        }
        return nil
    }
}
