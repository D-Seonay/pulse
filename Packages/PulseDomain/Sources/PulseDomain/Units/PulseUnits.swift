import Foundation
import Synchronization

/// The unit of displayed distances: kilometers, or miles in a region with the US or UK measurement system.
public enum DistanceUnit: String, Sendable, CaseIterable {
    case km
    case mi
}

/// The display units (prerequisite of the English version, #95). Everything is stored in kilograms and meters; only
/// display and input convert. Weight follows `UserProfile.weightUnit`, distance and height input follow the region's
/// measurement system (`Locale.current.measurementSystem`): no extra profile field. Numbers follow the app locale
/// (`PulseLocale`), with no superfluous decimal, like `PulseFormat`: in French with default settings, nothing changes.
public struct PulseUnits: Sendable, Equatable {
    static let poundsPerKilogram = 2.204_622_621_848_776
    static let metersPerMile = 1_609.344
    private static let dash = "\u{2014}"
    /// The decimals of a weight in pounds, at most.

    public let weightUnit: WeightUnit
    public let distanceUnit: DistanceUnit
    /// The unit of the entered height: feet and inches where distances are in miles, centimeters elsewhere.
    public let heightUnit: HeightUnit
    let locale: Locale

    public init(weightUnit: WeightUnit = .kg, measurementSystem: Locale.MeasurementSystem = Locale.current.measurementSystem,
                locale: Locale = PulseLocale.current) {
        self.weightUnit = weightUnit
        distanceUnit = measurementSystem == .metric ? .km : .mi
        heightUnit = measurementSystem == .metric ? .centimeters : .feetAndInches
        self.locale = locale
    }

    // MARK: - App units

    /// The weight unit chosen in Settings, which the app sets at launch and on each profile change, and which the widget
    /// extension rereads from the app group. Kilograms until something is set.
    private static let weightUnitStorage = Mutex(WeightUnit.kg)

    /// The units of a scope, in place of `current`: tests and previews that check a text in pounds or miles without touching
    /// the app's units.
    @TaskLocal public static var scoped: PulseUnits?

    /// The app's units: the weight from `UserProfile.weightUnit` (set by `setWeightUnit(_:)`), the distance from the region's
    /// measurement system, reread on each call. A displayed screen keeps its texts until its next reread.
    public static var current: PulseUnits {
        if let scoped { return scoped }
        return PulseUnits(weightUnit: weightUnitStorage.withLock { $0 },
                          measurementSystem: Locale.autoupdatingCurrent.measurementSystem)
    }

    /// Sets the app's weight unit (profile loaded or setting changed).
    public static func setWeightUnit(_ unit: WeightUnit) {
        weightUnitStorage.withLock { $0 = unit }
    }

    // MARK: - Weight

    /// « kg » or « lb ».
    public var weightSymbol: String { weightUnit.rawValue }

    public func displayedWeight(kilograms: Double) -> Double {
        weightUnit == .kg ? kilograms : kilograms * Self.poundsPerKilogram
    }

    /// An input in the displayed unit, converted to kilograms for storage.
    public func kilograms(displayed value: Double) -> Double {
        weightUnit == .kg ? value : value / Self.poundsPerKilogram
    }

    /// The decimals of a displayed weight: the ones requested, in kilograms as in pounds. In pounds, the value is first
    /// snapped to the quarter or tenth of a pound (`snappedWeight`).
    public func weightFractionDigits(_ maxFractionDigits: Int) -> Int {
        maxFractionDigits
    }

    /// A weight already in the displayed unit, as it reads. As is in kilograms. In pounds, to the quarter pound when the value
    /// falls within a twentieth of a pound of a quarter (plates and micro-plates: 1.25 lb stays « 1,25 »), to the tenth
    /// otherwise (100 kg make « 220,5 lb »). A load entered in pounds is stored in kilograms (135 lb → 61.2349 kg) and may come
    /// back rounded to the hundredth of a kilogram (134.99 lb); a hundredth is 0.022 lb, so it reads back as « 135 ».
    public func snappedWeight(displayed value: Double) -> Double {
        guard weightUnit == .lb, value.isFinite else { return value }
        let twentieths = (value * 20).rounded()
        if twentieths.truncatingRemainder(dividingBy: 5) == 0 { return twentieths / 20 }
        return (value * 10).rounded() / 10
    }

    /// A weight in the displayed unit, rounded as it is displayed (two decimals in kilograms, to the quarter or tenth of a
    /// pound in pounds): the starting value of an input field.
    public func editableWeight(kilograms: Double) -> Double {
        let displayed = displayedWeight(kilograms: kilograms)
        guard weightUnit == .kg else { return snappedWeight(displayed: displayed) }
        return (displayed * 100).rounded() / 100
    }

    /// A load step (increment) in the displayed unit. In pounds, to the nearest quarter pound, never below 0.25 lb: a step
    /// set in pounds (5 lb) reads back as is, and a step left in kilograms reads as the engine adds it (2.5 kg make
    /// 5.5 lb), never rounded to a round value the progression would not follow.
    public func displayedIncrement(kilograms: Double) -> Double {
        guard weightUnit == .lb else { return kilograms }
        let pounds = displayedWeight(kilograms: kilograms)
        return max(0.25, (pounds / 0.25).rounded() * 0.25)
    }

    /// « 62,5 », « 12 450 » (grouped), in the displayed unit, without a symbol.
    public func weightNumber(_ kilograms: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        displayedWeightNumber(displayedWeight(kilograms: kilograms), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    /// « 135 », from a value already in the displayed unit (input buffer, plate in pounds), without a symbol.
    public func displayedWeightNumber(_ value: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(snappedWeight(displayed: value), maxFractionDigits: weightFractionDigits(maxFractionDigits), grouped: grouped)
    }

    /// « 135 lb », from a value already in the displayed unit.
    public func displayedWeightText(_ value: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(displayedWeightNumber(value, maxFractionDigits: maxFractionDigits, grouped: grouped), weightSymbol)
    }

    /// « 82,5 kg », « 220,5 lb » (to the quarter or tenth of a pound). A non-finite value gives « — ».
    public func weight(_ kilograms: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(weightNumber(kilograms, maxFractionDigits: maxFractionDigits, grouped: grouped), weightSymbol)
    }

    // MARK: - Distance

    /// « km » or « mi ».
    public var distanceSymbol: String { distanceUnit.rawValue }

    /// Meters in kilometers or miles.
    public func displayedDistance(meters: Double) -> Double {
        meters / (distanceUnit == .km ? 1_000 : Self.metersPerMile)
    }

    /// Kilometers (run targets) in kilometers or miles; as is in kilometers, with no round trip through meters.
    public func displayedDistance(kilometres: Double) -> Double {
        distanceUnit == .km ? kilometres : kilometres * 1_000 / Self.metersPerMile
    }

    /// An input in kilometers or miles, converted to kilometers (run targets) for storage.
    public func kilometres(displayed value: Double) -> Double {
        distanceUnit == .km ? value : value * Self.metersPerMile / 1_000
    }

    /// The length of a run split (one kilometer or one mile), in meters.
    public var splitMeters: Double {
        distanceUnit == .km ? 1_000 : Self.metersPerMile
    }

    /// An input in kilometers or miles, converted to meters for storage.
    public func meters(displayed value: Double) -> Double {
        value * (distanceUnit == .km ? 1_000 : Self.metersPerMile)
    }

    /// « 7,5 », in the displayed unit, without a symbol.
    public func distanceNumber(meters: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(displayedDistance(meters: meters), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    /// « 8,42 km », « 5,23 mi ». A non-finite value gives « — ».
    public func distance(meters: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(distanceNumber(meters: meters, maxFractionDigits: maxFractionDigits, grouped: grouped), distanceSymbol)
    }

    /// « 7,5 km » for a target in kilometers, « 4,7 mi ».
    public func distance(kilometres: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(distanceNumber(kilometres: kilometres, maxFractionDigits: maxFractionDigits, grouped: grouped), distanceSymbol)
    }

    /// « 7,5 » for a target in kilometers, in the displayed unit, without a symbol.
    public func distanceNumber(kilometres: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(displayedDistance(kilometres: kilometres), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    // MARK: - Pace

    /// « /km » or « /mi ».
    public var paceSuffix: String { "/\(distanceSymbol)" }

    /// The seconds per displayed unit, rounded, of a pace in seconds per kilometer.
    public func paceSeconds(secondsPerKilometer: Double) -> Int {
        let seconds = distanceUnit == .km ? secondsPerKilometer : secondsPerKilometer * Self.metersPerMile / 1_000
        guard seconds.isFinite else { return 0 }
        return Int(seconds.rounded())
    }

    /// « 5'29"/km », « 8'49"/mi »; in English « 5:29/km », « 8:49/mi ».
    public func pace(secondsPerKilometer: Double) -> String {
        "\(paceClock(seconds: paceSeconds(secondsPerKilometer: secondsPerKilometer)))\(paceSuffix)"
    }

    /// « 5'29" » in French, « 5:29 » in English: seconds per unit of distance, without a unit.
    public func paceClock(seconds: Int) -> String {
        let rest = seconds % 60
        let padded = "\(rest < 10 ? "0" : "")\(rest)"
        return PulseLocale.isFrench(locale) ? "\(seconds / 60)'\(padded)\"" : "\(seconds / 60):\(padded)"
    }

    /// « 6:10–6:40 /km », « 9:56–10:44 /mi »: a pace range in seconds per kilometer, from the fastest to the slowest, in
    /// the style of a stopwatch in every language.
    public func paceRange(fastest: Int, slowest: Int) -> String {
        func clock(_ secondsPerKilometer: Int) -> String {
            let seconds = paceSeconds(secondsPerKilometer: Double(secondsPerKilometer))
            return "\(seconds / 60):\(seconds % 60 < 10 ? "0" : "")\(seconds % 60)"
        }
        return "\(clock(fastest))\u{2013}\(clock(slowest)) \(paceSuffix)"
    }

    // MARK: - Numbers

    private func number(_ value: Double, maxFractionDigits: Int, grouped: Bool) -> String {
        guard value.isFinite else { return Self.dash }
        let style = FloatingPointFormatStyle<Double>.number
            .locale(locale)
            .precision(.fractionLength(0...max(0, maxFractionDigits)))
            .grouping(grouped ? .automatic : .never)
        return value.formatted(style)
    }

    private func withSymbol(_ number: String, _ symbol: String) -> String {
        number == Self.dash ? number : "\(number) \(symbol)"
    }
}
