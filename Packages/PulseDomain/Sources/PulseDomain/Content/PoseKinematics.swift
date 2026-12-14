import Foundation

/// Les longueurs des segments, en unités de toile (une silhouette debout mesure environ 59).
public enum PoseProportions {
    public static let torso = 17.0
    public static let neck = 2.6
    public static let headRadius = 3.9
    public static let upperArm = 11.0
    public static let forearm = 9.6
    public static let hand = 2.6
    public static let thigh = 15.5
    public static let shin = 14.5
    public static let foot = 6.0
    /// De face : demi-largeur des épaules et des hanches.
    public static let shoulderHalfWidth = 6.3
    public static let hipHalfWidth = 3.8
}

/// Une chaîne de quatre articulations : épaule, coude, poignet, main pour un bras ; hanche, genou, cheville, orteils pour une
/// jambe.
public struct PoseChain: Sendable, Equatable {
    public let root: PoseJoint
    public let middle: PoseJoint
    public let end: PoseJoint
    public let tip: PoseJoint

    public static let nearArm = PoseChain(root: .shoulderNear, middle: .elbowNear, end: .wristNear, tip: .handNear)
    public static let farArm = PoseChain(root: .shoulderFar, middle: .elbowFar, end: .wristFar, tip: .handFar)
    public static let nearLeg = PoseChain(root: .hipNear, middle: .kneeNear, end: .ankleNear, tip: .toeNear)
    public static let farLeg = PoseChain(root: .hipFar, middle: .kneeFar, end: .ankleFar, tip: .toeFar)
}

/// La position de chaque articulation pour une pose, et le segment qui y mène (pour les points décalés).
public struct PoseJoints: Sendable, Equatable {
    public private(set) var points: [PoseJoint: PosePoint]

    public subscript(_ joint: PoseJoint) -> PosePoint {
        points[joint] ?? PosePoint(x: 0, y: 0)
    }

    /// Pour chaque articulation, celle d'où part le segment qui y finit ; la hanche, le cou et les épaules suivent le tronc.
    private static let parents: [PoseJoint: (from: PoseJoint, to: PoseJoint)] = {
        var parents: [PoseJoint: (from: PoseJoint, to: PoseJoint)] = [.head: (.neck, .head)]
        for joint in [PoseJoint.hip, .hipNear, .hipFar, .neck, .shoulderNear, .shoulderFar] {
            parents[joint] = (.hip, .neck)
        }
        for chain in [PoseChain.nearArm, .farArm, .nearLeg, .farLeg] {
            parents[chain.middle] = (chain.root, chain.middle)
            parents[chain.end] = (chain.middle, chain.end)
            parents[chain.tip] = (chain.end, chain.tip)
        }
        return parents
    }()

    /// Le point décrit par `spec` dans cette pose.
    public func point(_ spec: PosePointSpec) -> PosePoint {
        switch spec {
        case .fixed(let point):
            return point
        case .joint(let joint, let offset):
            let segment = Self.parents[joint] ?? (.hip, .neck)
            let start = self[segment.from]
            let end = self[segment.to]
            let length = hypot(end.x - start.x, end.y - start.y)
            let axis = length > 0 ? PosePoint(x: (end.x - start.x) / length, y: (end.y - start.y) / length) : PosePoint(x: 0, y: -1)
            let base = self[joint]
            return PosePoint(x: base.x + axis.x * offset.along - axis.y * offset.across + offset.dx,
                             y: base.y + axis.y * offset.along + axis.x * offset.across + offset.dy)
        }
    }

    func translated(by offset: PosePoint) -> PoseJoints {
        PoseJoints(points: points.mapValues { PosePoint(x: $0.x + offset.x, y: $0.y + offset.y) })
    }
}

/// La cinématique directe : de la hanche, segment par segment, puis tout glisse pour que l'articulation d'ancrage tombe sur
/// `at`.
public enum PoseKinematics {
    public static func joints(for frame: PoseKeyframe, view: PoseView, anchor: PoseJoint) -> PoseJoints {
        let pose = frame.resolved(view: view)
        let origin = PosePoint(x: 0, y: 0)
        let side = PosePoint(x: -PoseAngle.direction(pose.torso).y, y: PoseAngle.direction(pose.torso).x)
        let neck = offset(origin, PoseAngle.direction(pose.torso), PoseProportions.torso * (pose.torsoScale ?? 1))
        let shoulderSpread = view == .front ? PoseProportions.shoulderHalfWidth : 0
        let hipSpread = view == .front ? PoseProportions.hipHalfWidth : 0
        var points: [PoseJoint: PosePoint] = [
            .hip: origin,
            .neck: neck,
            .shoulderNear: offset(neck, side, -shoulderSpread),
            .shoulderFar: offset(neck, side, shoulderSpread),
            .hipNear: offset(origin, side, -hipSpread),
            .hipFar: offset(origin, side, hipSpread),
            .head: offset(neck, PoseAngle.direction(pose.torso + (pose.neck ?? 0)), PoseProportions.neck + PoseProportions.headRadius)
        ]
        for (arm, chain) in zip(pose.arms, [PoseChain.nearArm, .farArm]) {
            place(arm, along: chain, into: &points)
        }
        for (leg, chain) in zip(pose.legs, [PoseChain.nearLeg, .farLeg]) {
            place(leg, along: chain, footScale: view == .front ? 0.4 : 1, into: &points)
        }
        let unplaced = PoseJoints(points: points)
        let anchored = unplaced[anchor]
        return unplaced.translated(by: PosePoint(x: frame.at.x - anchored.x, y: frame.at.y - anchored.y))
    }

    /// Les articulations de l'illustration à `progress` (0 : départ, 1 : arrivée).
    public static func joints(for illustration: ExerciseIllustration, progress: Double) -> PoseJoints {
        let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
        return joints(for: frame, view: illustration.view, anchor: illustration.anchor)
    }

    private static func place(_ arm: PoseArm, along chain: PoseChain, into points: inout [PoseJoint: PosePoint]) {
        let root = points[chain.root] ?? PosePoint(x: 0, y: 0)
        let elbow = offset(root, PoseAngle.direction(arm.upper), PoseProportions.upperArm * (arm.upperScale ?? 1))
        let wrist = offset(elbow, PoseAngle.direction(arm.fore), PoseProportions.forearm * (arm.foreScale ?? 1))
        points[chain.middle] = elbow
        points[chain.end] = wrist
        points[chain.tip] = offset(wrist, PoseAngle.direction(arm.hand ?? arm.fore), PoseProportions.hand)
    }

    private static func place(_ leg: PoseLeg, along chain: PoseChain, footScale: Double, into points: inout [PoseJoint: PosePoint]) {
        let root = points[chain.root] ?? PosePoint(x: 0, y: 0)
        let knee = offset(root, PoseAngle.direction(leg.thigh), PoseProportions.thigh * (leg.thighScale ?? 1))
        let ankle = offset(knee, PoseAngle.direction(leg.shin), PoseProportions.shin * (leg.shinScale ?? 1))
        points[chain.middle] = knee
        points[chain.end] = ankle
        points[chain.tip] = offset(ankle, PoseAngle.direction(leg.foot ?? leg.shin - 90), PoseProportions.foot * footScale)
    }

    private static func offset(_ point: PosePoint, _ direction: PosePoint, _ length: Double) -> PosePoint {
        PosePoint(x: point.x + direction.x * length, y: point.y + direction.y * length)
    }
}
