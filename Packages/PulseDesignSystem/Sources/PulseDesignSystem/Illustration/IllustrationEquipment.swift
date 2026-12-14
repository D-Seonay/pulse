import PulseDomain
import SwiftUI

/// Un trait du matériel, en unités de toile : tracé fin, ou forme pleine (barre vue de bout, poignée). Derrière la silhouette
/// sauf `front`.
struct IllustrationStroke {
    enum Style {
        case hairline
        case line
        case lever
        case fill
    }

    let path: Path
    let style: Style
    let front: Bool
    /// Faux pour ce qui court sur toute la toile (le sol, le montant d'une poulie) : il ne compte pas dans le cadrage.
    var framed = true
}

/// Le matériel d'une illustration : le décor de la pose (bancs, sièges, rouleaux), puis la charge, dessinée d'après le
/// matériel de l'exercice là où la pose la tient. De profil, une barre se voit de bout : un disque.
enum IllustrationEquipment {
    static let barbellPlateRadius = 8.0
    static let ezBarPlateRadius = 5.8
    static let dumbbellRadius = 3.2
    static let medicineBallRadius = 3.6

    static func strokes(for illustration: ExerciseIllustration, joints: PoseJoints, equipment: Equipment) -> [IllustrationStroke] {
        var strokes = [floor(illustration.floor)]
        strokes += illustration.props.map { prop($0, joints: joints) }
        let loads = illustration.load.map(joints.point)
        strokes += cable(illustration, loads: loads, equipment: equipment)
        strokes += lever(illustration, loads: loads, equipment: equipment)
        if equipment == .barbell || equipment == .smithMachine, illustration.view == .front, loads.count == 2 {
            strokes += frontBarbell(loads[0], loads[1])
        } else {
            strokes += loads.flatMap { load(at: $0, equipment: equipment) }
        }
        return strokes
    }

    private static func floor(_ height: Double) -> IllustrationStroke {
        var path = Path()
        path.move(to: CGPoint(x: 3, y: height))
        path.addLine(to: CGPoint(x: PoseCanvas.width - 3, y: height))
        return IllustrationStroke(path: path, style: .hairline, front: false, framed: false)
    }

    private static func prop(_ prop: IllustrationProp, joints: PoseJoints) -> IllustrationStroke {
        let start = joints.point(prop.from)
        let end = prop.to.map(joints.point) ?? start
        switch prop.kind {
        case .pad:
            let radius = (prop.size ?? 3.4) / 2
            return IllustrationStroke(path: IllustrationBody.capsule(start, radius, end, radius), style: .line, front: prop.front)
        case .line:
            return IllustrationStroke(path: segment(start, end), style: .line, front: prop.front)
        case .circle:
            return IllustrationStroke(path: IllustrationBody.circle(start, prop.size ?? 2), style: .line, front: prop.front)
        case .disc:
            return IllustrationStroke(path: IllustrationBody.circle(start, prop.size ?? 1.2), style: .fill, front: prop.front)
        }
    }

    /// Le câble de chaque poulie (ou l'élastique) jusqu'à sa charge, la poulie et son montant.
    private static func cable(_ illustration: ExerciseIllustration, loads: [PosePoint], equipment: Equipment) -> [IllustrationStroke] {
        let anchors = illustration.cables
        guard !anchors.isEmpty, equipment == .cable || equipment == .band else { return [] }
        var strokes = loads.enumerated().map { index, load in
            IllustrationStroke(path: segment(anchors[min(index, anchors.count - 1)], load), style: .hairline, front: true)
        }
        for anchor in anchors {
            if equipment == .cable {
                strokes.append(IllustrationStroke(path: IllustrationBody.circle(anchor, 1.5), style: .line, front: false))
                let side = anchor.x < PoseCanvas.width / 2 ? -1.0 : 1.0
                let post = anchor.x + side * 2.6
                strokes.append(IllustrationStroke(path: segment(PosePoint(x: post, y: 2), PosePoint(x: post, y: illustration.floor)),
                                                  style: .line, front: false, framed: false))
            } else {
                strokes.append(IllustrationStroke(path: IllustrationBody.circle(anchor, 0.9), style: .fill, front: false))
            }
        }
        return strokes
    }

    /// Le bras de levier d'une machine, de son axe à chaque poignée.
    private static func lever(_ illustration: ExerciseIllustration, loads: [PosePoint], equipment: Equipment) -> [IllustrationStroke] {
        guard let pivot = illustration.pivot, equipment == .machine else { return [] }
        var strokes = loads.map { IllustrationStroke(path: segment(pivot, $0), style: .lever, front: false) }
        strokes.append(IllustrationStroke(path: IllustrationBody.circle(pivot, 1.5), style: .fill, front: false))
        return strokes
    }

    /// La charge tenue en un point.
    private static func load(at point: PosePoint, equipment: Equipment) -> [IllustrationStroke] {
        switch equipment {
        case .barbell, .smithMachine:
            plate(at: point, radius: barbellPlateRadius)
        case .ezBar:
            plate(at: point, radius: ezBarPlateRadius)
        case .dumbbell:
            plate(at: point, radius: dumbbellRadius)
        case .kettlebell:
            kettlebell(at: point)
        case .medicineBall:
            [IllustrationStroke(path: IllustrationBody.circle(point, medicineBallRadius), style: .line, front: true)]
        case .machine, .cable, .band:
            [IllustrationStroke(path: IllustrationBody.circle(point, 1.0), style: .fill, front: true)]
        case .bodyweight:
            []
        }
    }

    /// Un disque vu de face : sa tranche, un second cercle et le manchon plein au centre.
    private static func plate(at point: PosePoint, radius: Double) -> [IllustrationStroke] {
        [
            IllustrationStroke(path: IllustrationBody.circle(point, radius), style: .line, front: true),
            IllustrationStroke(path: IllustrationBody.circle(point, radius * 0.72), style: .hairline, front: true),
            IllustrationStroke(path: IllustrationBody.circle(point, min(1.3, radius * 0.3)), style: .fill, front: true)
        ]
    }

    private static func kettlebell(at point: PosePoint) -> [IllustrationStroke] {
        let body = PosePoint(x: point.x, y: point.y + 3.4)
        var handle = Path()
        handle.addArc(center: CGPoint(x: point.x, y: point.y + 1.2), radius: 1.6, startAngle: .degrees(200), endAngle: .degrees(340),
                      clockwise: false)
        return [
            IllustrationStroke(path: IllustrationBody.circle(body, 2.8), style: .line, front: true),
            IllustrationStroke(path: handle, style: .line, front: true)
        ]
    }

    /// De face, une barre traverse les deux mains, un disque debout à chaque bout.
    private static func frontBarbell(_ first: PosePoint, _ second: PosePoint) -> [IllustrationStroke] {
        let length = max(hypot(second.x - first.x, second.y - first.y), 0.01)
        let axis = PosePoint(x: (second.x - first.x) / length, y: (second.y - first.y) / length)
        func along(_ point: PosePoint, _ distance: Double) -> PosePoint {
            PosePoint(x: point.x + axis.x * distance, y: point.y + axis.y * distance)
        }
        let left = along(first, -9)
        let right = along(second, 9)
        var strokes = [IllustrationStroke(path: segment(along(first, -12), along(second, 12)), style: .lever, front: true)]
        for end in [left, right] {
            let normal = PosePoint(x: -axis.y * 7, y: axis.x * 7)
            strokes.append(IllustrationStroke(path: IllustrationBody.capsule(PosePoint(x: end.x - normal.x, y: end.y - normal.y), 1.1,
                                                                             PosePoint(x: end.x + normal.x, y: end.y + normal.y), 1.1),
                                              style: .line, front: true))
        }
        return strokes
    }

    static func segment(_ start: PosePoint, _ end: PosePoint) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: start.x, y: start.y))
        path.addLine(to: CGPoint(x: end.x, y: end.y))
        return path
    }
}
