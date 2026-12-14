import Foundation
import PulseDomain
import PulseServices

/// La saisie du clavier numérique intégré (spec M4 §14.4) : un tampon texte à la française, sans clavier système. Une machine
/// pure : chaque touche rend la valeur du tampon, `nil` quand il est vide.
///
/// Une durée se tape comme sur un minuteur (issue #153) : les chiffres entrent par la droite et le « : » se place tout seul,
/// 1, 3 puis 0 donnent « 1:30 », soit 90 secondes. Les deux derniers chiffres sont les secondes : « 0:90 » vaut 90 secondes.
///
/// Une charge se tape dans l'unité affichée (kilos ou livres, `units`) : le tampon, le pas −/+ et l'arrondi sont dans cette
/// unité, la valeur rendue est en kilos, comme elle est stockée.
public struct KeypadInput: Sendable, Equatable {
    public enum Key: Sendable, Equatable {
        case digit(Int)
        case comma
        case delete
        case minus
        case plus
        /// « Suivant » ne change pas le tampon : le modèle de séance déplace le champ.
        case next
    }

    /// Le pas de la charge est arrondi au quart de l'unité affichée (quart de kilo, quart de livre).
    static let weightGranularity = 0.25
    static let repsStep = 1.0
    static let secondsStep = 5.0
    /// Le pas −/+ d'une distance : un dixième de kilomètre (ou de mile).
    static let distanceStep = 0.1
    /// Une durée tient en quatre chiffres : 99:59 au plus.
    static let durationDigits = 4

    public let field: KeypadField.Kind
    /// L'incrément de l'exercice, en kilos.
    public let increment: Double
    /// Les unités de la saisie : la charge se tape en kilos ou en livres.
    public let units: PulseUnits
    public private(set) var text = ""
    /// Vrai juste après `start(with:)` et un pas −/+ : le chiffre suivant remplace la valeur au lieu de s'y ajouter.
    private var replacesOnNextKey = false

    public init(field: KeypadField.Kind, increment: Double, units: PulseUnits = .current) {
        self.field = field
        self.increment = increment
        self.units = units
    }

    /// Ouvre le champ sur sa valeur actuelle (en kilos pour une charge), qui s'efface au premier chiffre. Une charge s'affiche
    /// dans l'unité de la saisie, arrondie comme à l'écran : 61,23 kg s'ouvrent sur « 135 » en livres.
    public mutating func start(with value: Double?) {
        let shown: Double? = switch field {
        case .weight: value.map { units.editableWeight(kilograms: $0) }
        case .distance: value.map { (units.displayedDistance(meters: $0) * 100).rounded() / 100 }
        case .reps, .duration: value
        }
        text = shown.map(display) ?? ""
        replacesOnNextKey = value != nil
    }

    /// Le pas −/+ dans l'unité affichée : l'incrément de l'exercice converti (`PulseUnits.displayedIncrement`), une répétition,
    /// cinq secondes.
    public var displayedStep: Double {
        stepSize
    }

    /// Applique la touche et rend la valeur du tampon, en kilos pour une charge.
    @discardableResult
    public mutating func apply(_ key: Key) -> Double? {
        switch key {
        case let .digit(digit):
            append(String(digit))
        case .comma:
            append(",")
        case .delete:
            replacesOnNextKey = false
            text = field == .duration ? Self.masked(String(Self.digits(of: text).dropLast())) : String(text.dropLast())
        case .minus:
            step(by: -stepSize)
        case .plus:
            step(by: stepSize)
        case .next:
            break
        }
        return value
    }

    /// La valeur du tampon ; `nil` s'il est vide. Pour une durée, en secondes ; pour une charge, en kilos ; pour une distance, en
    /// mètres.
    public var value: Double? {
        guard let displayed = displayedValue else { return nil }
        switch field {
        case .weight: return units.kilograms(displayed: displayed)
        case .distance: return units.meters(displayed: displayed)
        case .reps, .duration: return displayed
        }
    }

    /// La valeur du tampon telle qu'elle est tapée : une charge dans l'unité affichée.
    public var displayedValue: Double? {
        if field == .duration { return Self.durationSeconds(text).map(Double.init) }
        return text.isEmpty ? nil : Double(text.replacingOccurrences(of: ",", with: "."))
    }

    /// « 1:30 » pour 90 secondes, « 0:05 » pour 5 : minutes, puis secondes sur deux chiffres, comme « Précédent » et
    /// « Dernière fois » (`SetDurationText`).
    public static func durationText(seconds: Int) -> String {
        SetDurationText.clock(seconds: seconds)
    }

    /// Les secondes d'une durée tapée : « 1:30 » et « 0:90 » font 90, « 45 » fait 45 ; `nil` vide ou illisible.
    public static func durationSeconds(_ text: String) -> Int? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1: return Int(text)
        case 2:
            guard let minutes = Int(parts[0]), let seconds = Int(parts[1]) else { return nil }
            return minutes * 60 + seconds
        default: return nil
        }
    }

    /// Les chiffres d'une durée tapée, sans le « : » ni les zéros de tête : « 1:30 » → « 130 ».
    private static func digits(of text: String) -> String {
        String(text.filter(\.isNumber).drop { $0 == "0" })
    }

    /// Les chiffres d'une durée, mis en forme de minuteur : « 130 » → « 1:30 », « 5 » → « 0:05 », rien → vide.
    private static func masked(_ digits: String) -> String {
        guard let number = Int(digits) else { return "" }
        return "\(number / 100):" + String(format: "%02d", number % 100)
    }

    private var stepSize: Double {
        switch field {
        case .weight: units.displayedIncrement(kilograms: increment)
        case .reps: Self.repsStep
        case .duration: Self.secondsStep
        case .distance: Self.distanceStep
        }
    }

    private var maxIntegerDigits: Int {
        switch field {
        case .weight: 4
        case .reps, .distance: 3
        case .duration: Self.durationDigits
        }
    }

    private var maxDecimals: Int { field == .weight || field == .distance ? 2 : 0 }

    private mutating func append(_ character: String) {
        // Une virgule refusée ne touche pas au tampon : elle n'efface pas la valeur qui attend d'être remplacée.
        if character == ",", maxDecimals == 0 { return }
        if replacesOnNextKey {
            text = ""
            replacesOnNextKey = false
        }
        if field == .duration {
            let digits = String((Self.digits(of: text) + character).drop { $0 == "0" })
            if digits.count <= Self.durationDigits { text = Self.masked(digits) }
            return
        }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let integer = parts.first.map(String.init) ?? ""
        let decimals = parts.count > 1 ? String(parts[1]) : nil
        if character == "," {
            guard decimals == nil else { return }
            text = (integer.isEmpty ? "0" : integer) + ","
        } else if let decimals {
            guard decimals.count < maxDecimals else { return }
            text += character
        } else if integer == "0" {
            text = character
        } else if integer.count < maxIntegerDigits {
            text += character
        }
    }

    private mutating func step(by delta: Double) {
        var next = max(0, (displayedValue ?? 0) + delta)
        if field == .weight { next = (next / Self.weightGranularity).rounded() * Self.weightGranularity }
        if field == .distance { next = (next * 100).rounded() / 100 }
        text = display(next)
        replacesOnNextKey = true
    }

    /// Une valeur telle que le champ l'affiche : « 1:30 » pour une durée, « 67,5 » sinon.
    private func display(_ value: Double) -> String {
        field == .duration ? Self.durationText(seconds: Int(value.rounded())) : Self.format(value)
    }

    /// Le tampon tel qu'il s'affiche : la virgule du tampon devient le séparateur décimal de la langue de l'app (« 67.5 » en
    /// anglais). Le tampon garde la virgule, quelle que soit la langue.
    public static func displayed(_ text: String) -> String {
        text.replacingOccurrences(of: ",", with: decimalSeparator)
    }

    /// Le séparateur décimal de la langue de l'app : « , » en français, « . » en anglais.
    public static var decimalSeparator: String {
        PulseLocale.current.decimalSeparator ?? ","
    }

    /// « 67,5 », « 70 » : au plus deux décimales, sans zéros inutiles.
    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
