import Foundation

/// Un effort de référence pour l'allure cible : une distance courue en un temps, le jour de la sortie. Gardé avec la cible pour
/// dire d'où elle vient (« d'après ton 5 km en 24:30 du 12 nov. »).
public struct RunPaceEffort: Sendable, Equatable, Codable {
    /// La distance de référence des allures (m).
    public static let fiveKMeters = 5_000.0
    /// L'exposant de la formule de Riegel.
    public static let riegelExponent = 1.06
    /// Les efforts plus anciens ne disent plus la forme du moment (jours).
    public static let windowDays = 180
    /// Sous cette distance, la formule de Riegel extrapole trop loin : l'effort n'est pas retenu (m).
    public static let minimumMeters = 3_000.0
    /// Un 5 km équivalent sous 12 min 30 est une erreur de mesure (le record du monde est à 12 min 35) ; au-delà d'une heure,
    /// c'est de la marche, qui ne dit rien de l'allure de course (s).
    public static let plausibleFiveKSeconds: ClosedRange<Double> = 750...3_600

    public var meters: Double
    public var seconds: Double
    /// Le début de la sortie.
    public var date: Date

    public init(meters: Double, seconds: Double, date: Date) {
        self.meters = meters
        self.seconds = seconds
        self.date = date
    }

    /// Le temps équivalent sur 5 km, par la formule de Riegel : T2 = T1 × (D2 / D1)^1,06 (s).
    public var fiveKSeconds: Double {
        guard meters > 0 else { return .infinity }
        return seconds * pow(Self.fiveKMeters / meters, Self.riegelExponent)
    }

    /// L'allure du 5 km équivalent (s/km).
    public var fiveKPace: Double {
        fiveKSeconds / (Self.fiveKMeters / 1_000)
    }

    /// Vrai si l'effort peut servir de référence : assez long, et un 5 km équivalent plausible.
    public var isUsable: Bool {
        meters >= Self.minimumMeters && seconds > 0 && Self.plausibleFiveKSeconds.contains(fiveKSeconds)
    }

    /// Le meilleur effort exploitable des `windowDays` derniers jours : le plus rapide une fois ramené à 5 km ; à égalité, le plus
    /// récent. `nil` sans effort exploitable.
    public static func best(of efforts: [RunPaceEffort], now: Date, calendar: Calendar) -> RunPaceEffort? {
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? .distantPast
        return efforts
            .filter { $0.isUsable && $0.date >= start && $0.date <= now }
            .min { $0.fiveKSeconds != $1.fiveKSeconds ? $0.fiveKSeconds < $1.fiveKSeconds : $0.date > $1.date }
    }
}

/// Une fourchette d'allure, en secondes par kilomètre : `fastest` est la borne la plus rapide (le plus petit nombre).
public struct RunPaceRange: Sendable, Equatable, Codable {
    public var fastest: Int
    public var slowest: Int

    public init(fastest: Int, slowest: Int) {
        self.fastest = fastest
        self.slowest = slowest
    }

    /// Vrai si l'allure est plus rapide que la borne rapide.
    public func isFaster(_ pace: Int) -> Bool { pace < fastest }

    /// Vrai si l'allure est plus lente que la borne lente.
    public func isSlower(_ pace: Int) -> Bool { pace > slowest }
}

/// L'allure cible d'une course planifiée, tirée d'un effort récent ramené à 5 km :
/// - sortie facile ou longue : allure 5 km + 60 à + 90 s/km, et 10 s/km de plus en fatigue modérée ;
/// - efforts d'un fractionné guidé : allure 5 km (± 5 s/km) pour un effort court (≤ 1 200 m ou ≤ 5 min), allure 10 km
///   (5 km × 1,04, ± 5 s/km) au-delà.
/// Aucune fréquence cardiaque : l'utilisateur peut ne pas avoir de montre.
public struct RunPaceTarget: Sendable, Equatable, Codable {
    /// Une allure tenue toute la sortie, ou celle des efforts d'un fractionné.
    public enum Kind: String, Sendable, Codable {
        case steady
        case effort
    }

    /// L'écart de la sortie facile avec l'allure 5 km (s/km).
    public static let easyOffset = 60...90
    /// Le glissement de la fourchette facile en fatigue modérée (s/km).
    public static let fatigueShift = 10
    /// La tolérance autour de l'allure d'un effort (s/km).
    public static let effortTolerance = 5
    /// L'allure 10 km d'après l'allure 5 km.
    public static let tenKFactor = 1.04
    /// Un effort jusqu'à cette distance (m) ou cette durée (s) se court à l'allure 5 km.
    public static let shortEffortMeters = 1_200
    public static let shortEffortSeconds = 300

    public var kind: Kind
    public var range: RunPaceRange
    /// L'effort d'où vient la cible.
    public var source: RunPaceEffort
    /// Vrai quand la fourchette facile a glissé de `fatigueShift` pour une fatigue modérée.
    public var isEased: Bool

    public init(kind: Kind, range: RunPaceRange, source: RunPaceEffort, isEased: Bool = false) {
        self.kind = kind
        self.range = range
        self.source = source
        self.isEased = isEased
    }

    /// La cible d'une course de type `runType` (et de son fractionné guidé), d'après `source`. `eased` : fatigue modérée, la
    /// fourchette facile glisse de 10 s/km (les efforts d'un fractionné, déjà allégé en répétitions, ne changent pas). `nil` sans
    /// effort exploitable, sans type, ou pour un fractionné non guidé (rien ne dit la longueur de ses efforts).
    public static func make(runType: RunType?, intervals: IntervalWorkout?, source: RunPaceEffort?,
                            eased: Bool) -> RunPaceTarget? {
        guard let source, source.isUsable, let runType else { return nil }
        let fiveK = source.fiveKPace
        switch runType {
        case .easy, .long:
            // La base est arrondie à 5 s : « 5:55–6:25 » se lit mieux que « 5:54–6:24 ».
            let base = Int((fiveK / 5).rounded()) * 5 + (eased ? fatigueShift : 0)
            return RunPaceTarget(kind: .steady,
                                 range: RunPaceRange(fastest: base + easyOffset.lowerBound, slowest: base + easyOffset.upperBound),
                                 source: source, isEased: eased)
        case .intervals:
            guard let intervals else { return nil }
            let pace = Int((isShort(intervals.clamped.effort) ? fiveK : fiveK * tenKFactor).rounded())
            return RunPaceTarget(kind: .effort,
                                 range: RunPaceRange(fastest: pace - effortTolerance, slowest: pace + effortTolerance),
                                 source: source)
        }
    }

    /// Vrai pour un effort court : jusqu'à 1 200 m, ou jusqu'à 5 min.
    public static func isShort(_ effort: IntervalLength) -> Bool {
        switch effort {
        case .meters(let meters): meters <= shortEffortMeters
        case .seconds(let seconds): seconds <= shortEffortSeconds
        }
    }
}
