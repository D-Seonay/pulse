import Foundation
import PulseServices

/// La saisie du clavier numérique intégré (spec M4 §14.4) : un tampon texte à la française, sans clavier système. Une machine
/// pure : chaque touche rend la valeur du tampon, `nil` quand il est vide.
///
/// Une durée se tape comme sur un minuteur (issue #153) : les chiffres entrent par la droite et le « : » se place tout seul,
/// 1, 3 puis 0 donnent « 1:30 », soit 90 secondes. Les deux derniers chiffres sont les secondes : « 0:90 » vaut 90 secondes.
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

    /// Le pas de la charge est arrondi au quart de kilo.
    static let weightGranularity = 0.25
    static let repsStep = 1.0
    static let secondsStep = 5.0
    /// Une durée tient en quatre chiffres : 99:59 au plus.
    static let durationDigits = 4

    public let field: KeypadField.Kind
    public let increment: Double
    public private(set) var text = ""
    /// Vrai juste après `start(with:)` et un pas −/+ : le chiffre suivant remplace la valeur au lieu de s'y ajouter.
    private var replacesOnNextKey = false

    public init(field: KeypadField.Kind, increment: Double) {
        self.field = field
        self.increment = increment
    }

    /// Ouvre le champ sur sa valeur actuelle, qui s'efface au premier chiffre.
    public mutating func start(with value: Double?) {
        text = value.map(display) ?? ""
        replacesOnNextKey = value != nil
    }

    /// Applique la touche et rend la valeur du tampon.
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

    /// La valeur du tampon ; `nil` s'il est vide. Pour une durée, en secondes.
    public var value: Double? {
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
        case .weight: increment
        case .reps: Self.repsStep
        case .duration: Self.secondsStep
        }
    }

    private var maxIntegerDigits: Int {
        switch field {
        case .weight: 4
        case .reps: 3
        case .duration: Self.durationDigits
        }
    }

    private var maxDecimals: Int { field == .weight ? 2 : 0 }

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
        var next = max(0, (value ?? 0) + delta)
        if field == .weight { next = (next / Self.weightGranularity).rounded() * Self.weightGranularity }
        text = display(next)
        replacesOnNextKey = true
    }

    /// Une valeur telle que le champ l'affiche : « 1:30 » pour une durée, « 67,5 » sinon.
    private func display(_ value: Double) -> String {
        field == .duration ? Self.durationText(seconds: Int(value.rounded())) : Self.format(value)
    }

    /// « 67,5 », « 70 » : au plus deux décimales, sans zéros inutiles.
    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
