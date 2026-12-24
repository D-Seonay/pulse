import PulseDomain
import SwiftUI

/// Draws an illustration in a `Canvas`: the figure in halftone dots (or solid for a thumbnail), each piece outlined by an
/// empty rim so that an arm reads in front of the torso, and the equipment in a thin line. The main muscles of the
/// exercise get solid dots, the rest of the body smaller dots, the back limbs smaller still: the contrast says what is
/// working, as on the muscle map.
/// What does not change from one frame to the next: the illustration, its equipment, the highlighted segments and the
/// frame of the whole movement. Prepared once per view, not per frame.
struct IllustrationScene {
    let illustration: ExerciseIllustration
    let equipment: Equipment
    let highlighted: Set<IllustrationSegment>
    let bounds: CGRect

    init(illustration: ExerciseIllustration, equipment: Equipment, highlighted: Set<Muscle> = []) {
        self.illustration = illustration
        self.equipment = equipment
        self.highlighted = IllustrationRenderer.segments(for: highlighted)
        bounds = IllustrationRenderer.bounds(for: illustration, equipment: equipment)
    }
}

enum IllustrationRenderer {
    enum Fill {
        case halftone
        case solid
    }

    /// The light (0…1) of each depth: back limbs, body, main muscles.
    static let farLevel = 0.14
    static let bodyLevel = 0.36
    static let highlightLevel = 0.74
    /// The empty rim around a piece, in canvas units.
    static let gap = 0.75

    /// The segments that carry a muscle.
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

    /// Brings `bounds` (in canvas units) to the center of `size`.
    static func transform(fitting bounds: CGRect, in size: CGSize) -> CGAffineTransform {
        guard bounds.width > 0, bounds.height > 0 else { return .identity }
        let scale = min(size.width / bounds.width, size.height / bounds.height)
        let dx = (size.width - bounds.width * scale) / 2 - bounds.minX * scale
        let dy = (size.height - bounds.height * scale) / 2 - bounds.minY * scale
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
    }

    /// The frame of the illustration over the whole movement: the figure, the setting and the load, with a margin; the floor
    /// and the pulley uprights do not count. The same for all frames of the loop, so that nothing jumps.
    static func bounds(for illustration: ExerciseIllustration, equipment: Equipment, margin: Double = 3) -> CGRect {
        var bounds = CGRect.null
        for progress in stride(from: 0.0, through: 1.0, by: 0.25) {
            let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
            let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
            let parts = IllustrationBody.parts(joints, view: illustration.view, torsoScale: frame.torsoScale ?? 1,
                                               showsLegs: illustration.showsLegs)
            for part in parts { bounds = bounds.union(part.shape.boundingRect) }
            for stroke in IllustrationEquipment.strokes(for: illustration, joints: joints, equipment: equipment) where stroke.framed {
                bounds = bounds.union(stroke.path.boundingRect)
            }
        }
        guard !bounds.isNull else { return CGRect(x: 0, y: 0, width: PoseCanvas.width, height: PoseCanvas.height) }
        // The floor stays in the frame when the figure gets close to it.
        if illustration.floor - bounds.maxY < 4 { bounds.size.height = max(bounds.height, illustration.floor - bounds.minY) }
        return bounds.insetBy(dx: -margin, dy: -margin)
    }

    /// Draws `scene` at `progress`: one pass per piece. The piece first erases its rim (a single merge operation), then fills
    /// in one go with the halftone prepared as a pattern (`tiledImage`): no more layer or clipping per shape.
    static func draw(_ scene: IllustrationScene, progress: Double, fill: Fill, in context: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        let illustration = scene.illustration
        let transform = transform(fitting: scene.bounds, in: size)
        let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: progress, view: illustration.view)
        let joints = PoseKinematics.joints(for: frame, view: illustration.view, anchor: illustration.anchor)
        let parts = IllustrationBody.parts(joints, view: illustration.view, torsoScale: frame.torsoScale ?? 1,
                                           showsLegs: illustration.showsLegs)
        let strokes = IllustrationEquipment.strokes(for: illustration, joints: joints, equipment: scene.equipment)
        let ink = PulsePalette.ink
        // A step set by the drawing size, not by the zoom: the halftone stays the same from one exercise to the next.
        let spacing = max(1.6, min(size.width, size.height * 1.25) / 85)
        let resolvedInk = ink.resolve(in: context.environment)
        var patterns: [Double: GraphicsContext.Shading] = [:]
        context.drawLayer { layer in
            for stroke in strokes where !stroke.front {
                draw(stroke, in: &layer, transform: transform, color: ink)
            }
            for part in parts {
                let shape = part.shape.applying(transform)
                layer.blendMode = .destinationOut
                layer.fill(shape, with: .color(.black))
                layer.stroke(shape, with: .color(.black), lineWidth: gap * 2 * transform.a)
                layer.blendMode = .normal
                switch fill {
                case .halftone:
                    let level = part.depth == .far ? farLevel : (scene.highlighted.contains(part.segment) ? highlightLevel : bodyLevel)
                    let pattern = patterns[level] ?? HalftoneTile(spacing: spacing, level: level).shading(color: resolvedInk)
                    patterns[level] = pattern
                    layer.fill(shape, with: pattern)
                case .solid:
                    layer.fill(shape, with: .color(ink.opacity(part.depth == .far ? 0.38 : 1)))
                }
            }
            for stroke in strokes where stroke.front {
                draw(stroke, in: &layer, transform: transform, color: ink)
            }
        }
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

    /// The halftone pattern: two rows of dots, the second shifted by half a step like a real halftone. Laid in tiles from
    /// the canvas origin, it aligns all pieces on a single grid.
    struct HalftoneTile {
        let size: CGSize
        let dots: [CGRect]

        init(spacing: CGFloat, level: Double) {
            let rowStep = spacing * 0.866
            size = CGSize(width: spacing, height: rowStep * 2)
            let radius = spacing * 0.5 * CGFloat(min(max(level, 0), 1).squareRoot())
            guard spacing > 0, radius >= 0.15 else {
                dots = []
                return
            }
            let centers = [CGPoint(x: spacing / 2, y: rowStep / 2), CGPoint(x: 0, y: rowStep * 1.5), CGPoint(x: spacing, y: rowStep * 1.5)]
            dots = centers.map { CGRect(x: $0.x - radius, y: $0.y - radius, width: radius * 2, height: radius * 2) }
        }

        /// The pattern in tiles, drawn in `color` (already resolved for the `Canvas` appearance): a small halftone image made
        /// once, in pixels at `pixelScale`, which the `Canvas` repeats.
        func shading(color: Color.Resolved, pixelScale: CGFloat = 3) -> GraphicsContext.Shading {
            let width = max(1, Int((size.width * pixelScale).rounded()))
            let height = max(1, Int((size.height * pixelScale).rounded()))
            guard !dots.isEmpty,
                  let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return .color(.clear)
            }
            let scaleX = CGFloat(width) / size.width
            let scaleY = CGFloat(height) / size.height
            // CoreGraphics counts y upward: the tile is flipped to keep the shifted row at the bottom.
            bitmap.translateBy(x: 0, y: CGFloat(height))
            bitmap.scaleBy(x: scaleX, y: -scaleY)
            bitmap.setFillColor(color.cgColor)
            for dot in dots {
                bitmap.fillEllipse(in: dot)
            }
            guard let image = bitmap.makeImage() else { return .color(.clear) }
            return .tiledImage(Image(decorative: image, scale: scaleX), origin: .zero)
        }
    }
}
