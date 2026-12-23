import Foundation

/// An exercise's illustration (#183): a figure in profile (or from the front) drawn in code, going from a start pose to an end
/// pose, with a bit of equipment. Several exercises share an illustration: the equipment held in the hand is derived from the
/// exercise's `Equipment`, the pose only says where it is held (`load`).
///
/// Coordinates live in a canvas of `PoseCanvas.width` × `PoseCanvas.height`, y pointing down; angles are in degrees, absolute:
/// 0 to the right, 90 downward. The figure faces right; lying on the back it has its head on the left, lying on the front its
/// head on the right (never mirrored, so the joints bend the right way).
public struct ExerciseIllustration: Sendable, Equatable, Codable, Identifiable {
    public var id: String
    public var view: PoseView
    /// The joint placed at `at` in every frame: the foot on the floor for a squat, the hand on the bar for a pull-up.
    public var anchor: PoseJoint
    /// The floor line, in y.
    public var floor: Double
    public var start: PoseKeyframe
    public var end: PoseKeyframe
    /// Where the exercise's load is held (bar, dumbbell, cable or machine handle); empty for bodyweight.
    public var load: [PosePointSpec]
    /// The pulleys (or band anchors) the cables start from: load n connects to pulley n, or to the last one.
    public var cables: [PosePoint]
    /// The axis of a machine's lever arm, connected to the load.
    public var pivot: PosePoint?
    public var props: [IllustrationProp]
    /// False for a view where the legs are not visible (lying, seen from the feet).
    public var showsLegs: Bool
    /// What the movement does, read by VoiceOver.
    public var description: LocalizedText

    public init(id: String, view: PoseView = .side, anchor: PoseJoint = .hip, floor: Double = PoseCanvas.defaultFloor,
                start: PoseKeyframe, end: PoseKeyframe, load: [PosePointSpec] = [], cables: [PosePoint] = [],
                pivot: PosePoint? = nil, props: [IllustrationProp] = [], showsLegs: Bool = true, description: LocalizedText) {
        self.id = id
        self.view = view
        self.anchor = anchor
        self.floor = floor
        self.start = start
        self.end = end
        self.load = load
        self.cables = cables
        self.pivot = pivot
        self.props = props
        self.showsLegs = showsLegs
        self.description = description
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        view = try container.decodeIfPresent(PoseView.self, forKey: .view) ?? .side
        anchor = try container.decodeIfPresent(PoseJoint.self, forKey: .anchor) ?? .hip
        floor = try container.decodeIfPresent(Double.self, forKey: .floor) ?? PoseCanvas.defaultFloor
        start = try container.decode(PoseKeyframe.self, forKey: .start)
        end = try container.decode(PoseKeyframe.self, forKey: .end)
        load = try container.decodeIfPresent([PosePointSpec].self, forKey: .load) ?? []
        cables = try container.decodeIfPresent([PosePoint].self, forKey: .cables) ?? []
        pivot = try container.decodeIfPresent(PosePoint.self, forKey: .pivot)
        props = try container.decodeIfPresent([IllustrationProp].self, forKey: .props) ?? []
        showsLegs = try container.decodeIfPresent(Bool.self, forKey: .showsLegs) ?? true
        description = try container.decode(LocalizedText.self, forKey: .description)
    }
}

/// The whole `exercise-illustrations.json` file.
public struct IllustrationCatalog: Sendable, Equatable, Codable {
    public var schemaVersion: Int
    public var illustrations: [ExerciseIllustration]

    public init(schemaVersion: Int, illustrations: [ExerciseIllustration]) {
        self.schemaVersion = schemaVersion
        self.illustrations = illustrations
    }
}

/// The illustration canvas: 100 × 80, floor at 78 by default.
public enum PoseCanvas {
    public static let width = 100.0
    public static let height = 80.0
    public static let defaultFloor = 78.0
}

/// In profile (the usual case) or from the front (lateral raises, abductions, side plank).
public enum PoseView: String, Sendable, Codable, CaseIterable {
    case side
    case front
}

/// The named joints. In profile, `…Near` is the limb on the viewer's side, `…Far` the one behind; from the front, `…Near` is on
/// the left of the screen.
public enum PoseJoint: String, Sendable, Codable, CaseIterable {
    case hip
    case hipNear
    case hipFar
    case neck
    case head
    case shoulderNear
    case shoulderFar
    case elbowNear
    case elbowFar
    case wristNear
    case wristFar
    case handNear
    case handFar
    case kneeNear
    case kneeFar
    case ankleNear
    case ankleFar
    case toeNear
    case toeFar
}

/// A point of the canvas, written `[x, y]` in the JSON.
public struct PosePoint: Sendable, Equatable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        x = try container.decode(Double.self)
        y = try container.decode(Double.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(x)
        try container.encode(y)
    }
}

/// A fixed point of the canvas (`[x, y]`), a joint (`"handNear"`), or an offset joint
/// (`{"joint": "hip", "along": 2, "across": -4, "dx": 0, "dy": 1}`): `along` follows the segment that ends at the joint (the torso
/// for the hip, the neck and the shoulders), `across` goes to its right when following it (the front of the torso), `dx` and `dy`
/// follow the canvas axes.
public enum PosePointSpec: Sendable, Equatable, Codable {
    case fixed(PosePoint)
    case joint(PoseJoint, PoseOffset = PoseOffset())

    private enum CodingKeys: String, CodingKey {
        case joint
        case along
        case across
        case dx
        case dy
    }

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let joint = try? single.decode(PoseJoint.self) {
            self = .joint(joint)
        } else if let point = try? PosePoint(from: decoder) {
            self = .fixed(point)
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            func value(_ key: CodingKeys) throws -> Double { try container.decodeIfPresent(Double.self, forKey: key) ?? 0 }
            self = try .joint(container.decode(PoseJoint.self, forKey: .joint),
                              PoseOffset(along: value(.along), across: value(.across), dx: value(.dx), dy: value(.dy)))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .fixed(let point):
            try point.encode(to: encoder)
        case .joint(let joint, let offset) where offset == PoseOffset():
            var container = encoder.singleValueContainer()
            try container.encode(joint)
        case .joint(let joint, let offset):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(joint, forKey: .joint)
            try container.encode(offset.along, forKey: .along)
            try container.encode(offset.across, forKey: .across)
            try container.encode(offset.dx, forKey: .dx)
            try container.encode(offset.dy, forKey: .dy)
        }
    }
}

/// The offset of a point attached to a joint: along the segment, across it, then along the canvas axes.
public struct PoseOffset: Sendable, Equatable {
    public var along: Double
    public var across: Double
    public var dx: Double
    public var dy: Double

    public init(along: Double = 0, across: Double = 0, dx: Double = 0, dy: Double = 0) {
        self.along = along
        self.across = across
        self.dx = dx
        self.dy = dy
    }
}

/// A scenery element: a pad (bench, seat, backrest, bolster), a line (machine frame, bench legs, bar), a circle (roller, ball)
/// or a filled disc (pull-up bar seen end-on). Behind the figure, except `front`.
public struct IllustrationProp: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case pad
        case line
        case circle
        case disc
    }

    public var kind: Kind
    public var from: PosePointSpec
    public var to: PosePointSpec?
    /// The thickness of a pad or the radius of a circle.
    public var size: Double?
    public var front: Bool

    public init(kind: Kind, from: PosePointSpec, to: PosePointSpec? = nil, size: Double? = nil, front: Bool = false) {
        self.kind = kind
        self.from = from
        self.to = to
        self.size = size
        self.front = front
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(Kind.self, forKey: .kind)
        from = try container.decode(PosePointSpec.self, forKey: .from)
        to = try container.decodeIfPresent(PosePointSpec.self, forKey: .to)
        size = try container.decodeIfPresent(Double.self, forKey: .size)
        front = try container.decodeIfPresent(Bool.self, forKey: .front) ?? false
    }
}
