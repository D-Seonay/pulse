import Foundation

/// L'illustration d'un exercice (#183) : une silhouette de profil (ou de face) dessinée en code, qui va d'une pose de départ à
/// une pose d'arrivée, et un peu de matériel. Plusieurs exercices partagent une illustration : le matériel tenu en main se
/// déduit de l'`Equipment` de l'exercice, la pose ne dit que où il se tient (`load`).
///
/// Les coordonnées vivent dans une toile de `PoseCanvas.width` × `PoseCanvas.height`, y vers le bas ; les angles sont en
/// degrés, absolus : 0 vers la droite, 90 vers le bas. La silhouette regarde à droite ; allongée sur le dos, elle a la tête
/// à gauche, sur le ventre la tête à droite (jamais en miroir, pour que les articulations plient du bon côté).
public struct ExerciseIllustration: Sendable, Equatable, Codable, Identifiable {
    public var id: String
    public var view: PoseView
    /// L'articulation posée en `at` à chaque image : le pied au sol pour un squat, la main sur la barre pour une traction.
    public var anchor: PoseJoint
    /// La ligne du sol, en y.
    public var floor: Double
    public var start: PoseKeyframe
    public var end: PoseKeyframe
    /// Où se tient la charge de l'exercice (barre, haltère, poignée de poulie ou de machine) ; vide pour le poids du corps.
    public var load: [PosePointSpec]
    /// Les poulies (ou accroches d'élastique) d'où partent les câbles : la charge n relie la poulie n, ou la dernière.
    public var cables: [PosePoint]
    /// L'axe du bras de levier d'une machine, relié à la charge.
    public var pivot: PosePoint?
    public var props: [IllustrationProp]
    /// Faux pour une vue où les jambes ne se voient pas (allongé vu depuis les pieds).
    public var showsLegs: Bool
    /// Ce que fait le mouvement, lu par VoiceOver.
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

/// Le fichier `exercise-illustrations.json` entier.
public struct IllustrationCatalog: Sendable, Equatable, Codable {
    public var schemaVersion: Int
    public var illustrations: [ExerciseIllustration]

    public init(schemaVersion: Int, illustrations: [ExerciseIllustration]) {
        self.schemaVersion = schemaVersion
        self.illustrations = illustrations
    }
}

/// La toile des illustrations : 100 × 80, sol à 78 par défaut.
public enum PoseCanvas {
    public static let width = 100.0
    public static let height = 80.0
    public static let defaultFloor = 78.0
}

/// De profil (le cas courant) ou de face (élévations latérales, abductions, planche latérale).
public enum PoseView: String, Sendable, Codable, CaseIterable {
    case side
    case front
}

/// Les articulations nommées. De profil, `…Near` est le membre côté spectateur, `…Far` celui de derrière ; de face, `…Near`
/// est à gauche de l'écran.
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

/// Un point de la toile, écrit `[x, y]` dans le JSON.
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

/// Un point fixe de la toile (`[x, y]`), une articulation (`"handNear"`), ou une articulation décalée
/// (`{"joint": "hip", "along": 2, "across": -4, "dx": 0, "dy": 1}`) : `along` suit le segment qui finit à l'articulation (le tronc
/// pour la hanche, le cou et les épaules), `across` part à sa droite quand on le suit (l'avant du tronc), `dx` et `dy` suivent
/// les axes de la toile.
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

/// Le décalage d'un point accroché à une articulation : le long du segment, en travers, puis sur les axes de la toile.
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

/// Un élément du décor : un coussin (banc, siège, dossier, boudin), un trait (cadre de machine, pieds de banc, barre),
/// un cercle (rouleau, ballon) ou un disque plein (barre de traction vue de bout). Derrière la silhouette, sauf `front`.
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
    /// L'épaisseur d'un coussin ou le rayon d'un cercle.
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
