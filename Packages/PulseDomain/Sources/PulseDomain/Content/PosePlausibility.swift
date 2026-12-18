import Foundation

/// Les garde-fous d'une illustration, au départ, à l'arrivée et tous les dixièmes entre les deux : des articulations qui
/// plient du bon côté et dans leur amplitude, rien hors de la toile ni sous le sol, pas de NaN. Les bornes sont larges : elles
/// attrapent un genou plié à l'envers ou un angle tapé de travers, pas un style.
public enum PosePlausibility {
    /// Flexion du coude et du genou, de profil : 0 tendu, positif plié.
    public static let elbowRange = -8.0...165.0
    public static let kneeRange = -8.0...165.0
    /// Flexion de la hanche : 0 debout, 90 assis, négatif jambe en arrière.
    public static let hipRange = -50.0...178.0
    /// Flexion de l'épaule : 0 bras le long du corps, 180 bras au-dessus de la tête, négatif bras en arrière.
    public static let shoulderRange = -95.0...200.0
    /// Angle tibia / pied : 90 à plat, moins en flexion, plus pointe tendue.
    public static let ankleRange = 35.0...150.0
    public static let wristRange = -95.0...95.0
    public static let neckRange = -65.0...65.0
    public static let scaleRange = 0.05...1.0
    /// Marge autour de la toile et sous le sol.
    public static let margin = 1.5

    public static func issues(in illustration: ExerciseIllustration) -> [String] {
        var issues: [String] = []
        for (name, frame) in [("départ", illustration.start), ("arrivée", illustration.end)] {
            issues += frameIssues(frame, view: illustration.view).map { "\(name) : \($0)" }
            let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
            issues += placementIssues(joints, illustration: illustration).map { "\(name) : \($0)" }
        }
        // Les poses intermédiaires aussi : l'interpolation suit les angles tels qu'écrits, un sens mal choisi plie un coude à
        // l'envers ou fait passer un bras dans la tête en cours de mouvement.
        for step in 1...9 {
            let progress = Double(step) / 10
            let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
            let label = "t = 0,\(step)"
            issues += frameIssues(frame, view: illustration.view).map { "\(label) : \($0)" }
            let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
            issues += placementIssues(joints, illustration: illustration).map { "\(label) : \($0)" }
        }
        return issues
    }

    /// Les angles d'une pose.
    public static func frameIssues(_ frame: PoseKeyframe, view: PoseView) -> [String] {
        var issues: [String] = []
        if !(1...2).contains(frame.arms.count) { issues.append("\(frame.arms.count) bras") }
        if !(1...2).contains(frame.legs.count) { issues.append("\(frame.legs.count) jambes") }
        let pose = frame.resolved(view: view)
        let armValues: [Double] = pose.arms.flatMap { [$0.upper, $0.fore, $0.hand ?? 0, $0.upperScale ?? 1, $0.foreScale ?? 1] }
        let legValues: [Double] = pose.legs.flatMap { [$0.thigh, $0.shin, $0.foot ?? 0, $0.thighScale ?? 1, $0.shinScale ?? 1] }
        let values: [Double] = [pose.at.x, pose.at.y, pose.torso, pose.neck ?? 0, pose.torsoScale ?? 1] + armValues + legValues
        guard values.allSatisfy(\.isFinite) else { return issues + ["valeur non finie"] }
        let armScales: [Double] = pose.arms.flatMap { [$0.upperScale ?? 1, $0.foreScale ?? 1] }
        let legScales: [Double] = pose.legs.flatMap { [$0.thighScale ?? 1, $0.shinScale ?? 1] }
        let scales: [Double] = [pose.torsoScale ?? 1] + armScales + legScales
        if !scales.allSatisfy(scaleRange.contains) { issues.append("échelle hors de \(scaleRange)") }
        check(pose.neck ?? 0, neckRange, "cou", into: &issues)
        for (index, arm) in pose.arms.enumerated() {
            check(wristFlexion(arm), wristRange, "poignet \(index + 1)", into: &issues)
            if view == .side {
                // An abducted arm is only seen in projection from the side: its elbow may look bent either way.
                if arm.abducted == true {
                    check(abs(elbowFlexion(arm)), 0...elbowRange.upperBound, "coude \(index + 1)", into: &issues)
                } else {
                    check(elbowFlexion(arm), elbowRange, "coude \(index + 1)", into: &issues)
                }
                check(shoulderFlexion(arm, torso: pose.torso), shoulderRange, "épaule \(index + 1)", into: &issues)
            } else {
                check(abs(elbowFlexion(arm)), 0...elbowRange.upperBound, "coude \(index + 1)", into: &issues)
            }
        }
        for (index, leg) in pose.legs.enumerated() {
            if view == .side {
                check(kneeFlexion(leg), kneeRange, "genou \(index + 1)", into: &issues)
                check(hipFlexion(leg, torso: pose.torso), hipRange, "hanche \(index + 1)", into: &issues)
                check(ankleAngle(leg), ankleRange, "cheville \(index + 1)", into: &issues)
            } else {
                check(abs(kneeFlexion(leg)), 0...kneeRange.upperBound, "genou \(index + 1)", into: &issues)
            }
        }
        return issues
    }

    public static func elbowFlexion(_ arm: PoseArm) -> Double { PoseAngle.signed(arm.upper - arm.fore) }
    public static func wristFlexion(_ arm: PoseArm) -> Double { PoseAngle.signed((arm.hand ?? arm.fore) - arm.fore) }
    public static func kneeFlexion(_ leg: PoseLeg) -> Double { PoseAngle.signed(leg.shin - leg.thigh) }
    public static func ankleAngle(_ leg: PoseLeg) -> Double { PoseAngle.signed(leg.shin - (leg.foot ?? leg.shin - 90)) }
    public static func hipFlexion(_ leg: PoseLeg, torso: Double) -> Double {
        180 - PoseAngle.wrapped(leg.thigh - torso, from: -10)
    }
    public static func shoulderFlexion(_ arm: PoseArm, torso: Double) -> Double {
        180 - PoseAngle.wrapped(arm.upper - torso, from: -30)
    }

    private static func check(_ value: Double, _ range: ClosedRange<Double>, _ name: String, into issues: inout [String]) {
        if !range.contains(value) { issues.append("\(name) à \(Int(value.rounded()))°, hors de \(range)") }
    }

    private static func placementIssues(_ joints: PoseJoints, illustration: ExerciseIllustration) -> [String] {
        var issues: [String] = []
        let visible = PoseJoint.allCases.filter { illustration.showsLegs || !legJoints.contains($0) }
        for joint in visible {
            let point = joints[joint]
            guard point.x.isFinite, point.y.isFinite else {
                issues.append("\(joint.rawValue) non fini")
                continue
            }
            let radius = joint == .head ? PoseProportions.headRadius : 0
            if point.x - radius < -margin || point.x + radius > PoseCanvas.width + margin || point.y - radius < -margin {
                issues.append("\(joint.rawValue) hors de la toile")
            } else if point.y > illustration.floor + margin {
                issues.append("\(joint.rawValue) sous le sol")
            }
        }
        return issues
    }

    private static let legJoints: Set<PoseJoint> = [.kneeNear, .kneeFar, .ankleNear, .ankleFar, .toeNear, .toeFar]
}
