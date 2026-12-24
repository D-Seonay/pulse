import PulseDomain
import SwiftUI

/// The pieces of the figure of an illustration, from back to front: back arm and leg, torso and head, front leg then
/// arm. Each piece is a single path made of shapes (tapered capsules, circles) all oriented the same way: filled with
/// the non-zero rule, it gives their union, which the halftone fills in one go.
struct IllustrationBodyPart {
    enum Depth {
        case far
        case near
    }

    let segment: IllustrationSegment
    let depth: Depth
    let shape: Path

    init(segment: IllustrationSegment, depth: Depth, shapes: [Path]) {
        self.segment = segment
        self.depth = depth
        var shape = Path()
        for piece in shapes {
            shape.addPath(piece)
        }
        self.shape = shape
    }
}

/// The body segments, to highlight the main muscles of the exercise.
enum IllustrationSegment: Hashable, CaseIterable {
    case torso
    case head
    case upperArm
    case forearm
    case thigh
    case shin
    case foot
}

enum IllustrationBody {
    /// Limb radii at their two ends, in canvas units.
    private static let upperArmRadii = (2.5, 1.8)
    private static let forearmRadii = (1.75, 1.25)
    private static let handRadii = (1.25, 1.1)
    private static let thighRadii = (3.8, 2.5)
    private static let shinRadii = (2.4, 1.45)
    private static let footRadii = (1.35, 0.85)
    private static let neckRadius = 1.6

    /// The pieces in drawing order, in canvas units.
    static func parts(_ joints: PoseJoints, view: PoseView, torsoScale: Double, showsLegs: Bool) -> [IllustrationBodyPart] {
        let farDepth: IllustrationBodyPart.Depth = view == .side ? .far : .near
        var parts: [IllustrationBodyPart] = []
        parts += arm(joints, .farArm, depth: farDepth)
        if showsLegs {
            parts += leg(joints, .farLeg, view: view, depth: farDepth)
        }
        parts.append(IllustrationBodyPart(segment: .torso, depth: .near, shapes: [torso(joints, view: view, scale: torsoScale)]))
        parts.append(IllustrationBodyPart(segment: .head, depth: .near, shapes: [
            capsule(joints[.neck], neckRadius, joints[.head], neckRadius),
            circle(joints[.head], PoseProportions.headRadius)
        ]))
        if showsLegs {
            parts += leg(joints, .nearLeg, view: view, depth: .near)
        }
        parts += arm(joints, .nearArm, depth: .near)
        return parts
    }

    private static func arm(_ joints: PoseJoints, _ chain: PoseChain, depth: IllustrationBodyPart.Depth) -> [IllustrationBodyPart] {
        let (shoulder, elbow, wrist, hand) = (chain.root, chain.middle, chain.end, chain.tip)
        return [
            IllustrationBodyPart(segment: .upperArm, depth: depth, shapes: [
                circle(joints[shoulder], upperArmRadii.0 + 0.4),
                capsule(joints[shoulder], upperArmRadii.0, joints[elbow], upperArmRadii.1)
            ]),
            IllustrationBodyPart(segment: .forearm, depth: depth, shapes: [
                capsule(joints[elbow], forearmRadii.0, joints[wrist], forearmRadii.1),
                capsule(joints[wrist], handRadii.0, joints[hand], handRadii.1)
            ])
        ]
    }

    private static func leg(_ joints: PoseJoints, _ chain: PoseChain, view: PoseView,
                            depth: IllustrationBodyPart.Depth) -> [IllustrationBodyPart] {
        let (hip, knee) = (chain.root, chain.middle)
        let anklePoint = joints[chain.end]
        let toePoint = joints[chain.tip]
        // In profile, the heel sticks out a little behind the ankle.
        let heel = view == .side ? point(anklePoint, toward: toePoint, distance: -1.1) : anklePoint
        return [
            IllustrationBodyPart(segment: .thigh, depth: depth, shapes: [
                capsule(joints[hip], thighRadii.0, joints[knee], thighRadii.1)
            ]),
            IllustrationBodyPart(segment: .shin, depth: depth, shapes: [
                capsule(joints[knee], shinRadii.0, anklePoint, shinRadii.1)
            ]),
            IllustrationBodyPart(segment: .foot, depth: depth, shapes: [
                capsule(heel, footRadii.0, toePoint, footRadii.1)
            ])
        ]
    }

    /// The torso: in profile, an arched back and a chest; from the front, shoulders wider than the waist.
    static func torso(_ joints: PoseJoints, view: PoseView, scale: Double) -> Path {
        let hip = joints[.hip]
        let neck = joints[.neck]
        let length = hypot(neck.x - hip.x, neck.y - hip.y)
        guard length > 0.01 else { return circle(hip, 4) }
        let axis = PosePoint(x: (neck.x - hip.x) / length, y: (neck.y - hip.y) / length)
        let across = PosePoint(x: -axis.y, y: axis.x)
        let outline = view == .side ? sideTorso : frontTorso
        // The shortened torso (seen from the feet) keeps its thickness: only the height shrinks.
        let unit = PoseProportions.torso * max(scale, 0.01)
        let points = outline.map { along, offset in
            PosePoint(x: hip.x + axis.x * along * unit + across.x * offset, y: hip.y + axis.y * along * unit + across.y * offset)
        }
        // Same direction as the capsules (negative signed area): otherwise the torso and an arm crossing it would cancel out.
        return smoothClosed(signedArea(points) > 0 ? points.reversed() : points)
    }

    /// The signed area of a polygon (shoelace formula): its sign gives the direction of travel.
    static func signedArea(_ points: [PosePoint]) -> Double {
        zip(points, points.dropFirst() + points.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y } / 2
    }

    /// Torso profile: (share of the length, forward offset), from the lower back to the shoulder then from the chest to the belly.
    private static let sideTorso: [(Double, Double)] = [
        (-0.08, -3.4), (0.12, -4.2), (0.42, -3.3), (0.72, -3.9), (0.93, -3.6), (1.06, -2.0),
        (1.07, 1.6), (0.93, 4.1), (0.74, 4.4), (0.56, 3.4), (0.34, 3.3), (0.12, 3.8), (-0.1, 2.6)
    ]

    private static let frontTorso: [(Double, Double)] = [
        (-0.14, 0), (-0.06, -5.2), (0.14, -5.4), (0.42, -4.7), (0.66, -5.4), (0.9, -7.2), (1.06, -6.4), (1.1, 0),
        (1.06, 6.4), (0.9, 7.2), (0.66, 5.4), (0.42, 4.7), (0.14, 5.4), (-0.06, 5.2)
    ]

    // MARK: Shapes

    /// A circle drawn in the same direction as the capsules, so that their union fills without a hole.
    static func circle(_ center: PosePoint, _ radius: Double) -> Path {
        var path = Path()
        path.addLines(arc(center: center, radius: radius, from: 0, sweep: -2 * .pi))
        path.closeSubpath()
        return path
    }

    /// A tapered capsule: two circles joined by their outer tangents.
    static func capsule(_ start: PosePoint, _ startRadius: Double, _ end: PosePoint, _ endRadius: Double) -> Path {
        let distance = hypot(end.x - start.x, end.y - start.y)
        guard distance > abs(startRadius - endRadius) + 0.01 else {
            return startRadius >= endRadius ? circle(start, startRadius) : circle(end, endRadius)
        }
        let heading = atan2(end.y - start.y, end.x - start.x)
        let spread = acos((startRadius - endRadius) / distance)
        var points: [CGPoint] = []
        points += arc(center: end, radius: endRadius, from: heading + spread, sweep: -2 * spread)
        points += arc(center: start, radius: startRadius, from: heading - spread, sweep: -(2 * .pi - 2 * spread))
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private static func arc(center: PosePoint, radius: Double, from angle: Double, sweep: Double) -> [CGPoint] {
        let steps = max(3, Int(abs(sweep) / (.pi / 10)))
        return (0...steps).map { step in
            let value = angle + sweep * Double(step) / Double(steps)
            return CGPoint(x: center.x + cos(value) * radius, y: center.y + sin(value) * radius)
        }
    }

    private static func point(_ from: PosePoint, toward to: PosePoint, distance: Double) -> PosePoint {
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > 0 else { return from }
        return PosePoint(x: from.x + (to.x - from.x) / length * distance, y: from.y + (to.y - from.y) / length * distance)
    }

    /// A closed curve through every point (Catmull-Rom as Bezier curves).
    static func smoothClosed(_ points: [PosePoint]) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        let count = points.count
        path.move(to: CGPoint(x: points[0].x, y: points[0].y))
        for index in 0..<count {
            let previous = points[(index - 1 + count) % count]
            let current = points[index]
            let next = points[(index + 1) % count]
            let after = points[(index + 2) % count]
            let control1 = CGPoint(x: current.x + (next.x - previous.x) / 6, y: current.y + (next.y - previous.y) / 6)
            let control2 = CGPoint(x: next.x - (after.x - current.x) / 6, y: next.y - (after.y - current.y) / 6)
            path.addCurve(to: CGPoint(x: next.x, y: next.y), control1: control1, control2: control2)
        }
        path.closeSubpath()
        return path
    }
}
