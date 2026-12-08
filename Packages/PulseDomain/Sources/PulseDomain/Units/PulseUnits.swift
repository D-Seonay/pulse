import Foundation
import Synchronization

/// L'unité des distances affichées : kilomètres, ou miles dans une région au système de mesure américain ou britannique.
public enum DistanceUnit: String, Sendable, CaseIterable {
    case km
    case mi
}

/// Les unités d'affichage (prérequis de la version anglaise, #95). Tout est stocké en kilos et en mètres ; seuls l'affichage et
/// la saisie convertissent. Le poids suit `UserProfile.weightUnit`, la distance et la saisie de la taille le système de mesure de
/// la région (`Locale.current.measurementSystem`) : aucun champ de profil en plus. Les nombres suivent la locale de l'app (`PulseLocale`),
/// sans décimale superflue, comme `PulseFormat` : en français avec les réglages par défaut, rien ne change à l'écran.
public struct PulseUnits: Sendable, Equatable {
    static let poundsPerKilogram = 2.204_622_621_848_776
    static let metersPerMile = 1_609.344
    private static let dash = "\u{2014}"
    /// Les décimales d'un poids en livres, au plus.

    public let weightUnit: WeightUnit
    public let distanceUnit: DistanceUnit
    /// L'unité de la taille saisie : pieds et pouces là où les distances sont en miles, centimètres ailleurs.
    public let heightUnit: HeightUnit
    let locale: Locale

    public init(weightUnit: WeightUnit = .kg, measurementSystem: Locale.MeasurementSystem = Locale.current.measurementSystem,
                locale: Locale = PulseLocale.current) {
        self.weightUnit = weightUnit
        distanceUnit = measurementSystem == .metric ? .km : .mi
        heightUnit = measurementSystem == .metric ? .centimeters : .feetAndInches
        self.locale = locale
    }

    // MARK: - Unités de l'app

    /// L'unité de poids choisie dans Réglages, que l'app pose au chargement et à chaque changement du profil, et que l'extension
    /// des widgets relit dans le groupe d'apps. Des kilos tant que rien n'est posé.
    private static let weightUnitStorage = Mutex(WeightUnit.kg)

    /// Les unités d'une portée, à la place de `current` : tests et aperçus qui vérifient un texte en livres ou en miles sans toucher
    /// aux unités de l'app.
    @TaskLocal public static var scoped: PulseUnits?

    /// Les unités de l'app : le poids de `UserProfile.weightUnit` (posé par `setWeightUnit(_:)`), la distance du système de mesure
    /// de la région, relu à chaque appel. Un écran affiché garde ses textes jusqu'à sa prochaine relecture.
    public static var current: PulseUnits {
        if let scoped { return scoped }
        return PulseUnits(weightUnit: weightUnitStorage.withLock { $0 },
                          measurementSystem: Locale.autoupdatingCurrent.measurementSystem)
    }

    /// Pose l'unité de poids de l'app (profil chargé ou réglage changé).
    public static func setWeightUnit(_ unit: WeightUnit) {
        weightUnitStorage.withLock { $0 = unit }
    }

    // MARK: - Poids

    /// « kg » ou « lb ».
    public var weightSymbol: String { weightUnit.rawValue }

    public func displayedWeight(kilograms: Double) -> Double {
        weightUnit == .kg ? kilograms : kilograms * Self.poundsPerKilogram
    }

    /// Une saisie dans l'unité affichée, ramenée en kilos pour le stockage.
    public func kilograms(displayed value: Double) -> Double {
        weightUnit == .kg ? value : value / Self.poundsPerKilogram
    }

    /// Les décimales d'un poids affiché : celles demandées, en kilos comme en livres. En livres, la valeur est d'abord ramenée
    /// au quart ou au dixième de livre (`snappedWeight`).
    public func weightFractionDigits(_ maxFractionDigits: Int) -> Int {
        maxFractionDigits
    }

    /// Un poids déjà dans l'unité affichée, tel qu'il se lit. Tel quel en kilos. En livres, au quart de livre quand la valeur
    /// tombe à un vingtième de livre d'un quart (disques et micro-disques : 1,25 lb reste « 1,25 »), au dixième sinon (100 kg
    /// font « 220,5 lb »). Une charge saisie en livres est stockée en kilos (135 lb → 61,2349 kg) et peut revenir arrondie au
    /// centième de kilo (134,99 lb) ; un centième de kilo vaut 0,022 lb, donc elle se relit « 135 ».
    public func snappedWeight(displayed value: Double) -> Double {
        guard weightUnit == .lb, value.isFinite else { return value }
        let twentieths = (value * 20).rounded()
        if twentieths.truncatingRemainder(dividingBy: 5) == 0 { return twentieths / 20 }
        return (value * 10).rounded() / 10
    }

    /// Un poids dans l'unité affichée, arrondi comme il s'affiche (deux décimales en kilos, au quart ou au dixième de livre en livres) :
    /// la valeur de départ d'un champ de saisie.
    public func editableWeight(kilograms: Double) -> Double {
        let displayed = displayedWeight(kilograms: kilograms)
        guard weightUnit == .kg else { return snappedWeight(displayed: displayed) }
        return (displayed * 100).rounded() / 100
    }

    /// Un pas de charge (incrément) dans l'unité affichée. En livres, au quart de livre près, sans descendre sous 0,25 lb : un pas
    /// réglé en livres (5 lb) se relit tel quel, et un pas resté en kilos se lit tel que le moteur l'ajoute (2,5 kg font 5,5 lb),
    /// jamais arrondi à une valeur ronde que la progression ne suivrait pas.
    public func displayedIncrement(kilograms: Double) -> Double {
        guard weightUnit == .lb else { return kilograms }
        let pounds = displayedWeight(kilograms: kilograms)
        return max(0.25, (pounds / 0.25).rounded() * 0.25)
    }

    /// « 62,5 », « 12 450 » (groupé), dans l'unité affichée, sans symbole.
    public func weightNumber(_ kilograms: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        displayedWeightNumber(displayedWeight(kilograms: kilograms), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    /// « 135 », d'une valeur déjà dans l'unité affichée (tampon de saisie, disque en livres), sans symbole.
    public func displayedWeightNumber(_ value: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(snappedWeight(displayed: value), maxFractionDigits: weightFractionDigits(maxFractionDigits), grouped: grouped)
    }

    /// « 135 lb », d'une valeur déjà dans l'unité affichée.
    public func displayedWeightText(_ value: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(displayedWeightNumber(value, maxFractionDigits: maxFractionDigits, grouped: grouped), weightSymbol)
    }

    /// « 82,5 kg », « 220,5 lb » (au quart ou au dixième de livre). Une valeur non finie donne « — ».
    public func weight(_ kilograms: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(weightNumber(kilograms, maxFractionDigits: maxFractionDigits, grouped: grouped), weightSymbol)
    }

    // MARK: - Distance

    /// « km » ou « mi ».
    public var distanceSymbol: String { distanceUnit.rawValue }

    /// Des mètres en kilomètres ou en miles.
    public func displayedDistance(meters: Double) -> Double {
        meters / (distanceUnit == .km ? 1_000 : Self.metersPerMile)
    }

    /// Des kilomètres (objectifs de course) en kilomètres ou en miles ; tels quels en kilomètres, sans aller-retour par les mètres.
    public func displayedDistance(kilometres: Double) -> Double {
        distanceUnit == .km ? kilometres : kilometres * 1_000 / Self.metersPerMile
    }

    /// Une saisie en kilomètres ou en miles, ramenée en kilomètres (objectifs de course) pour le stockage.
    public func kilometres(displayed value: Double) -> Double {
        distanceUnit == .km ? value : value * Self.metersPerMile / 1_000
    }

    /// La longueur d'un tronçon de course (un kilomètre ou un mile), en mètres.
    public var splitMeters: Double {
        distanceUnit == .km ? 1_000 : Self.metersPerMile
    }

    /// Une saisie en kilomètres ou en miles, ramenée en mètres pour le stockage.
    public func meters(displayed value: Double) -> Double {
        value * (distanceUnit == .km ? 1_000 : Self.metersPerMile)
    }

    /// « 7,5 », dans l'unité affichée, sans symbole.
    public func distanceNumber(meters: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(displayedDistance(meters: meters), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    /// « 8,42 km », « 5,23 mi ». Une valeur non finie donne « — ».
    public func distance(meters: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(distanceNumber(meters: meters, maxFractionDigits: maxFractionDigits, grouped: grouped), distanceSymbol)
    }

    /// « 7,5 km » d'un objectif en kilomètres, « 4,7 mi ».
    public func distance(kilometres: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        withSymbol(distanceNumber(kilometres: kilometres, maxFractionDigits: maxFractionDigits, grouped: grouped), distanceSymbol)
    }

    /// « 7,5 » d'un objectif en kilomètres, dans l'unité affichée, sans symbole.
    public func distanceNumber(kilometres: Double, maxFractionDigits: Int, grouped: Bool = false) -> String {
        number(displayedDistance(kilometres: kilometres), maxFractionDigits: maxFractionDigits, grouped: grouped)
    }

    // MARK: - Allure

    /// « /km » ou « /mi ».
    public var paceSuffix: String { "/\(distanceSymbol)" }

    /// Les secondes par unité affichée, arrondies, d'une allure en secondes par kilomètre.
    public func paceSeconds(secondsPerKilometer: Double) -> Int {
        let seconds = distanceUnit == .km ? secondsPerKilometer : secondsPerKilometer * Self.metersPerMile / 1_000
        guard seconds.isFinite else { return 0 }
        return Int(seconds.rounded())
    }

    /// « 5'29"/km », « 8'49"/mi » ; en anglais « 5:29/km », « 8:49/mi ».
    public func pace(secondsPerKilometer: Double) -> String {
        "\(paceClock(seconds: paceSeconds(secondsPerKilometer: secondsPerKilometer)))\(paceSuffix)"
    }

    /// « 5'29" » en français, « 5:29 » en anglais : des secondes par unité de distance, sans unité.
    public func paceClock(seconds: Int) -> String {
        let rest = seconds % 60
        let padded = "\(rest < 10 ? "0" : "")\(rest)"
        return PulseLocale.isFrench(locale) ? "\(seconds / 60)'\(padded)\"" : "\(seconds / 60):\(padded)"
    }

    /// « 6:10–6:40 /km », « 9:56–10:44 /mi » : une fourchette d'allure en secondes par kilomètre, de la plus rapide à la plus
    /// lente, à la manière d'un chrono dans toutes les langues.
    public func paceRange(fastest: Int, slowest: Int) -> String {
        func clock(_ secondsPerKilometer: Int) -> String {
            let seconds = paceSeconds(secondsPerKilometer: Double(secondsPerKilometer))
            return "\(seconds / 60):\(seconds % 60 < 10 ? "0" : "")\(seconds % 60)"
        }
        return "\(clock(fastest))\u{2013}\(clock(slowest)) \(paceSuffix)"
    }

    // MARK: - Nombres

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
