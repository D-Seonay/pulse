import PulseDomain
import SwiftUI

/// Dessine une illustration dans un `Canvas` : la silhouette en trame de points (ou pleine pour une vignette), chaque morceau
/// détouré d'un liseré vide pour qu'un bras se lise devant le tronc, et le matériel en trait fin. Les muscles principaux de
/// l'exercice prennent des points pleins, le reste du corps des points plus petits, les membres de derrière plus petits encore :
/// le contraste dit ce qui travaille, comme sur la carte musculaire.
enum IllustrationRenderer {
    enum Fill {
        case halftone
        case solid
    }

    /// La lumière (0…1) de chaque profondeur : membres de derrière, corps, muscles principaux.
    static let farLevel = 0.14
    static let bodyLevel = 0.36
    static let highlightLevel = 0.74
    /// Le liseré vide autour d'un morceau, en unités de toile.
    static let gap = 0.75

    /// Les segments qui portent un muscle.
    static func segments(for muscles: Set<Muscle>) -> Set<IllustrationSegment> {
        Set(muscles.map { muscle -> IllustrationSegment in
            switch muscle {
            case .chest, .traps, .lats, .upperBack, .lowerBack, .abs, .obliques: .torso
            case .frontDelts, .sideDelts, .rearDelts, .biceps, .triceps: .upperArm
            case .forearms: .forearm
            case .quads, .hamstrings, .glutes, .adductors, .abductors, .hipFlexors: .thigh
            case .calves: .shin
            }
        })
    }

    /// Ramène `bounds` (en unités de toile) au centre de `size`.
    static func transform(fitting bounds: CGRect, in size: CGSize) -> CGAffineTransform {
        guard bounds.width > 0, bounds.height > 0 else { return .identity }
        let scale = min(size.width / bounds.width, size.height / bounds.height)
        let dx = (size.width - bounds.width * scale) / 2 - bounds.minX * scale
        let dy = (size.height - bounds.height * scale) / 2 - bounds.minY * scale
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
    }

    /// Le cadre de l'illustration sur tout le mouvement : la silhouette, le décor et la charge, avec une marge ; le sol et les
    /// montants de poulie n'y comptent pas. Le même pour toutes les images de la boucle, pour que rien ne saute.
    static func bounds(for illustration: ExerciseIllustration, equipment: Equipment, margin: Double = 3) -> CGRect {
        var bounds = CGRect.null
        for progress in stride(from: 0.0, through: 1.0, by: 0.25) {
            let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
            let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
            let parts = IllustrationBody.parts(joints, view: illustration.view, torsoScale: frame.torsoScale ?? 1,
                                               showsLegs: illustration.showsLegs)
            for shape in parts.flatMap(\.shapes) { bounds = bounds.union(shape.boundingRect) }
            for stroke in IllustrationEquipment.strokes(for: illustration, joints: joints, equipment: equipment) where stroke.framed {
                bounds = bounds.union(stroke.path.boundingRect)
            }
        }
        guard !bounds.isNull else { return CGRect(x: 0, y: 0, width: PoseCanvas.width, height: PoseCanvas.height) }
        // Le sol reste dans le cadre quand la silhouette s'en approche.
        if illustration.floor - bounds.maxY < 4 { bounds.size.height = max(bounds.height, illustration.floor - bounds.minY) }
        return bounds.insetBy(dx: -margin, dy: -margin)
    }

    // swiftlint:disable:next function_parameter_count
    static func draw(_ illustration: ExerciseIllustration, progress: Double, equipment: Equipment, highlighted: Set<Muscle>, fill: Fill,
                     in context: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        let transform = transform(fitting: bounds(for: illustration, equipment: equipment), in: size)
        let scale = transform.a
        let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
        let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
        let parts = IllustrationBody.parts(joints, view: illustration.view, torsoScale: frame.torsoScale ?? 1,
                                           showsLegs: illustration.showsLegs)
        let strokes = IllustrationEquipment.strokes(for: illustration, joints: joints, equipment: equipment)
        let lit = segments(for: highlighted)
        let ink = PulsePalette.ink
        context.drawLayer { layer in
            for stroke in strokes where !stroke.front {
                draw(stroke, in: &layer, transform: transform, color: ink)
            }
            for part in parts {
                let shapes = part.shapes.map { $0.applying(transform) }
                clear(shapes, in: &layer, width: gap * 2 * scale)
                let level = part.depth == .far ? farLevel : (lit.contains(part.segment) ? highlightLevel : bodyLevel)
                switch fill {
                case .halftone:
                    // Un pas fixé par la taille du dessin, pas par le zoom : la trame reste la même d'un exercice à l'autre.
                    let spacing = max(1.6, min(size.width, size.height * 1.25) / 85)
                    for shape in shapes {
                        layer.drawLayer { clipped in
                            clipped.clip(to: shape)
                            clipped.fill(dots(in: shape.boundingRect, spacing: spacing, level: level), with: .color(ink))
                        }
                    }
                case .solid:
                    for shape in shapes {
                        layer.fill(shape, with: .color(ink.opacity(part.depth == .far ? 0.38 : 1)))
                    }
                }
            }
            for stroke in strokes where stroke.front {
                draw(stroke, in: &layer, transform: transform, color: ink)
            }
        }
    }

    /// Efface ce qui est déjà dessiné sous les formes, élargies du liseré.
    private static func clear(_ shapes: [Path], in context: inout GraphicsContext, width: CGFloat) {
        context.blendMode = .destinationOut
        for shape in shapes {
            context.fill(shape, with: .color(.black))
            context.stroke(shape, with: .color(.black), lineWidth: width)
        }
        context.blendMode = .normal
    }

    private static func draw(_ stroke: IllustrationStroke, in context: inout GraphicsContext, transform: CGAffineTransform,
                             color: Color) {
        let path = stroke.path.applying(transform)
        let scale = transform.a
        switch stroke.style {
        case .fill:
            context.fill(path, with: .color(color.opacity(0.85)))
        case .hairline:
            context.stroke(path, with: .color(color.opacity(0.4)), lineWidth: max(0.5, 0.32 * scale))
        case .line:
            context.stroke(path, with: .color(color.opacity(0.7)),
                           style: StrokeStyle(lineWidth: max(0.6, 0.5 * scale), lineCap: .round, lineJoin: .round))
        case .lever:
            context.stroke(path, with: .color(color.opacity(0.7)),
                           style: StrokeStyle(lineWidth: max(0.9, 1.0 * scale), lineCap: .round))
        }
    }

    /// Les points de la trame dans `rect`, calés sur la grille de toute la toile (rangées décalées d'un demi-pas) pour que les
    /// morceaux se raccordent sans couture.
    static func dots(in rect: CGRect, spacing: CGFloat, level: Double) -> Path {
        var path = Path()
        guard spacing > 0, rect.width > 0, rect.height > 0, level > 0 else { return path }
        let radius = spacing * 0.5 * CGFloat(min(level, 1).squareRoot())
        let rowStep = spacing * 0.866
        var row = max(0, Int(((rect.minY - rowStep / 2) / rowStep).rounded(.down)))
        var y = rowStep / 2 + CGFloat(row) * rowStep
        while y <= rect.maxY + radius {
            let shift = row.isMultiple(of: 2) ? spacing / 2 : spacing
            var x = shift + ((rect.minX - shift) / spacing).rounded(.down) * spacing
            while x <= rect.maxX + radius {
                path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                x += spacing
            }
            y += rowStep
            row += 1
        }
        return path
    }
}
