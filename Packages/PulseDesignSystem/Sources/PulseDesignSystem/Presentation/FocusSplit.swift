/// The label of the strength / endurance slider of the mockup: « 60 / 40 ».
public enum FocusSplit {
    /// `focus`: 0 = all strength, 1 = all endurance. Both shares are rounded and always add up to 100.
    /// A value outside 0...1 is brought back into the interval; a non-numeric value is the 50 / 50 balance.
    public static func label(focus: Double) -> String {
        let safe = focus.isNaN ? 0.5 : min(max(focus, 0), 1)
        let endurance = Int((safe * 100).rounded())
        return "\(100 - endurance) / \(endurance)"
    }

    /// `focus` brought into 0...1 and rounded to the tenth: the slider step (`FocusSlider`) otherwise leaves float errors
    /// like 0.30000000000000004 in the saved profile.
    public static func snapped(_ focus: Double) -> Double {
        let safe = focus.isNaN ? 0.5 : min(max(focus, 0), 1)
        return (safe * 10).rounded() / 10
    }
}
