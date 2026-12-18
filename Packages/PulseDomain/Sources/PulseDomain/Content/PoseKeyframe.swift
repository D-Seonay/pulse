import Foundation

/// Un bras : angles absolus du bras, de l'avant-bras et de la main (par défaut dans l'axe de l'avant-bras). Les échelles
/// raccourcissent un segment qui part vers le spectateur (raccourci de perspective), 1 par défaut.
public struct PoseArm: Sendable, Equatable, Codable {
    public var upper: Double
    public var fore: Double
    public var hand: Double?
    public var upperScale: Double?
    public var foreScale: Double?
    /// The arm reaches out to the side (hands on a bar behind the neck): seen from the side, its elbow may look bent backwards.
    public var abducted: Bool?

    public init(upper: Double, fore: Double, hand: Double? = nil, upperScale: Double? = nil, foreScale: Double? = nil,
                abducted: Bool? = nil) {
        self.upper = upper
        self.fore = fore
        self.hand = hand
        self.upperScale = upperScale
        self.foreScale = foreScale
        self.abducted = abducted
    }
}

/// Une jambe : angles absolus de la cuisse, du tibia et du pied (par défaut à angle droit du tibia, pointe en avant).
public struct PoseLeg: Sendable, Equatable, Codable {
    public var thigh: Double
    public var shin: Double
    public var foot: Double?
    public var thighScale: Double?
    public var shinScale: Double?

    public init(thigh: Double, shin: Double, foot: Double? = nil, thighScale: Double? = nil, shinScale: Double? = nil) {
        self.thigh = thigh
        self.shin = shin
        self.foot = foot
        self.thighScale = thighScale
        self.shinScale = shinScale
    }
}

/// Une pose : l'articulation d'ancrage de l'illustration posée en `at`, l'angle du tronc (de la hanche vers les épaules), la
/// tête (en écart au tronc), puis un ou deux bras et une ou deux jambes (le second reprend le premier s'il manque).
public struct PoseKeyframe: Sendable, Equatable, Codable {
    public var at: PosePoint
    public var torso: Double
    public var neck: Double?
    public var torsoScale: Double?
    public var arms: [PoseArm]
    public var legs: [PoseLeg]

    public init(at: PosePoint, torso: Double, neck: Double? = nil, torsoScale: Double? = nil, arms: [PoseArm], legs: [PoseLeg]) {
        self.at = at
        self.torso = torso
        self.neck = neck
        self.torsoScale = torsoScale
        self.arms = arms
        self.legs = legs
    }

    /// La pose sans rien d'implicite : deux bras, deux jambes, mains, pieds, cou et échelles remplis.
    public func resolved(view: PoseView) -> PoseKeyframe {
        func arm(_ arm: PoseArm) -> PoseArm {
            PoseArm(upper: arm.upper, fore: arm.fore, hand: arm.hand ?? arm.fore, upperScale: arm.upperScale ?? 1,
                    foreScale: arm.foreScale ?? 1, abducted: arm.abducted)
        }
        func leg(_ leg: PoseLeg) -> PoseLeg {
            let foot = leg.foot ?? (view == .side ? leg.shin - 90 : leg.shin)
            return PoseLeg(thigh: leg.thigh, shin: leg.shin, foot: foot, thighScale: leg.thighScale ?? 1, shinScale: leg.shinScale ?? 1)
        }
        let arms = (self.arms.first.map { [$0, self.arms.count > 1 ? self.arms[1] : $0] } ?? []).map(arm)
        let legs = (self.legs.first.map { [$0, self.legs.count > 1 ? self.legs[1] : $0] } ?? []).map(leg)
        return PoseKeyframe(at: at, torso: torso, neck: neck ?? 0, torsoScale: torsoScale ?? 1, arms: arms, legs: legs)
    }

    /// La pose à `progress` entre `start` (0) et `end` (1) : chaque angle va de sa valeur de départ à sa valeur d'arrivée telles
    /// qu'écrites, l'ancrage glisse en ligne droite. C'est le JSON qui fixe le sens : un bras de −88 à 100 passe devant (par 6),
    /// de −88 à −260 il passerait derrière la tête. `progress` est borné à 0…1.
    public static func interpolate(_ start: PoseKeyframe, _ end: PoseKeyframe, progress: Double, view: PoseView) -> PoseKeyframe {
        let from = start.resolved(view: view)
        let to = end.resolved(view: view)
        let amount = progress.isFinite ? min(max(progress, 0), 1) : 0
        func lerp(_ first: Double, _ last: Double) -> Double { first + (last - first) * amount }
        func turn(_ first: Double, _ last: Double) -> Double { lerp(first, last) }
        func turn(_ first: Double?, _ last: Double?) -> Double { lerp(first ?? 0, last ?? first ?? 0) }
        func lerp(_ first: Double?, _ last: Double?) -> Double { lerp(first ?? 1, last ?? first ?? 1) }
        let arms = zip(from.arms, to.arms).map { first, last in
            PoseArm(upper: turn(first.upper, last.upper), fore: turn(first.fore, last.fore), hand: turn(first.hand, last.hand),
                    upperScale: lerp(first.upperScale, last.upperScale), foreScale: lerp(first.foreScale, last.foreScale),
                    abducted: first.abducted == true || last.abducted == true ? true : nil)
        }
        let legs = zip(from.legs, to.legs).map { first, last in
            PoseLeg(thigh: turn(first.thigh, last.thigh), shin: turn(first.shin, last.shin), foot: turn(first.foot, last.foot),
                    thighScale: lerp(first.thighScale, last.thighScale), shinScale: lerp(first.shinScale, last.shinScale))
        }
        return PoseKeyframe(at: PosePoint(x: lerp(from.at.x, to.at.x), y: lerp(from.at.y, to.at.y)), torso: turn(from.torso, to.torso),
                            neck: turn(from.neck, to.neck), torsoScale: lerp(from.torsoScale, to.torsoScale), arms: arms, legs: legs)
    }
}

/// Les angles en degrés.
public enum PoseAngle {
    /// L'angle ramené dans −180…180.
    public static func signed(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value <= -180 { value += 360 }
        return value
    }

    /// L'angle ramené dans `lower`…`lower + 360`.
    public static func wrapped(_ degrees: Double, from lower: Double) -> Double {
        var value = (degrees - lower).truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        return value + lower
    }

    /// Le vecteur unitaire d'un angle (y vers le bas).
    public static func direction(_ degrees: Double) -> PosePoint {
        let radians = degrees * .pi / 180
        return PosePoint(x: cos(radians), y: sin(radians))
    }
}
