import Foundation

/// An arm: absolute angles of the arm, the forearm and the hand (by default in line with the forearm). The scales shorten a
/// segment that points toward the viewer (perspective foreshortening), 1 by default.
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

/// A leg: absolute angles of the thigh, the shin and the foot (by default at a right angle to the shin, toes forward).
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

/// A pose: the illustration's anchor joint placed at `at`, the torso angle (from the hip to the shoulders), the head (relative
/// to the torso), then one or two arms and one or two legs (the second copies the first if missing).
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

    /// The pose with nothing implicit: two arms, two legs, hands, feet, neck and scales filled in.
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

    /// The pose at `progress` between `start` (0) and `end` (1): each angle goes from its start value to its end value as written,
    /// the anchor slides in a straight line. The JSON sets the direction: an arm from −88 to 100 passes in front (by 6), from −88
    /// to −260 it would pass behind the head. `progress` is clamped to 0…1.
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

/// Angles in degrees.
public enum PoseAngle {
    /// The angle brought into −180…180.
    public static func signed(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value <= -180 { value += 360 }
        return value
    }

    /// The angle brought into `lower`…`lower + 360`.
    public static func wrapped(_ degrees: Double, from lower: Double) -> Double {
        var value = (degrees - lower).truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        return value + lower
    }

    /// The unit vector of an angle (y pointing down).
    public static func direction(_ degrees: Double) -> PosePoint {
        let radians = degrees * .pi / 180
        return PosePoint(x: cos(radians), y: sin(radians))
    }
}
