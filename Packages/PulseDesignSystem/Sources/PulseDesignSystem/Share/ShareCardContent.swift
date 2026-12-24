import CoreGraphics
import Foundation

/// What the share card of a session or a run shows: the label (« SÉANCE », « COURSE »), the title, the date, at most four
/// figures, the records broken, and a drawing (the muscle map or the route). `caption` is the text sent with the image
/// (Messages, WhatsApp…) and read by VoiceOver: the title, the figures, then the link to Pulse.
public struct ShareCardContent: Equatable, Sendable {
    /// The drawing at the center of the card.
    public enum Visual: Equatable, Sendable {
        case none
        /// The muscle map levels, from 1 to 4.
        case muscles([MuscleMapRegion: Int])
        /// The route scaled into the unit square (see `ShareRoute.normalized`).
        case route([CGPoint])
        /// One very large figure, alone in the center: the value of a record (« 96 kg ») and what it measures (« 1RM estimé »).
        case hero(value: String, label: String)
        /// A night's hypnogram, in white bars on its rows.
        case hypnogram(ShareCardHypnogram)
        /// One very large figure, without a trophy (« 142 » and « séances »); the unit after the figure is written small
        /// (« 412,3 t »). The year recap.
        case figure(value: String, label: String)
        /// The grid of the weeks of a year (`YearDotGrid`): one column of seven levels per week, `nil` outside the period; the
        /// columns of `highlighted` in the signal color.
        case yearGrid(weeks: [[Int?]], highlighted: Set<Int>)
    }

    /// The Pulse page on the App Store, added to the shared text.
    public static let appStoreLink = "https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id6829265826"

    /// The number of figures the card shows, on two columns.
    public static let maxMetrics = 4

    public var eyebrow: String
    public var title: String
    public var subtitle: String
    public var metrics: [ShareCardMetric]
    public var highlights: [String]
    public var visual: Visual
    /// True: the image without a background also carries « pulserecovery.app » at the bottom (the year recap); the other cards
    /// go without it, the PULSE mark at the top is enough for them.
    public var signsSticker: Bool

    public init(eyebrow: String, title: String, subtitle: String, metrics: [ShareCardMetric], highlights: [String] = [],
                visual: Visual = .none, signsSticker: Bool = false) {
        self.signsSticker = signsSticker
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.metrics = Array(metrics.prefix(Self.maxMetrics))
        self.highlights = highlights
        self.visual = visual
    }

    /// « Push · 1 h 05 · 12 séries · 4 250 kg », then « Suivi avec Pulse : https://apps.apple.com/… » on a new line. The figure of
    /// a record follows the title: « Développé couché · 96 kg · 85 kg × 5 ».
    public var caption: String {
        var hero: [String] = []
        if case .hero(let value, _) = visual { hero = [value] }
        if case .figure(let value, let label) = visual { hero = ["\(value) \(label)"] }
        let head = ([title] + hero + metrics.map(\.caption)).filter { !$0.isEmpty }.joined(separator: " · ")
        let link = String(localized: "Suivi avec Pulse : \(Self.appStoreLink)", bundle: .module)
        return head + "\n" + link
    }

    /// The name of the shared file: « Pulse - Push.png », without the characters a file name rejects.
    public var fileName: String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Pulse.png" : "Pulse - \(cleaned).png"
    }

    /// The name of the file of the image without a background: « Pulse - Push (sans fond).png ».
    public var stickerFileName: String {
        String(fileName.dropLast(".png".count)) + " (sans fond).png"
    }
}

/// One figure of the card: « 4 250 » above « KG SOULEVÉS ». `caption` is its form in the shared text: « 4 250 kg ».
public struct ShareCardMetric: Equatable, Sendable {
    public var value: String
    public var label: String
    public var caption: String

    public init(value: String, label: String, caption: String? = nil) {
        self.value = value
        self.label = label
        self.caption = caption ?? "\(value) \(label)"
    }
}

/// The image format: the story (9:16) or the post (4:5), both 1,080 pixels wide.
public enum ShareCardFormat: String, CaseIterable, Identifiable, Sendable {
    case story
    case post

    public var id: String { rawValue }

    /// The size of the drawing in points; the image is rendered at `ShareCardFormat.scale`.
    public var size: CGSize {
        switch self {
        case .story: CGSize(width: 360, height: 640)
        case .post: CGSize(width: 360, height: 450)
        }
    }

    /// 360 pt × 3 = 1,080 pixels, the width Instagram, TikTok and Snapchat expect.
    public static let scale: CGFloat = 3

    public var title: String {
        switch self {
        case .story: String(localized: "Story", bundle: .module)
        case .post: String(localized: "Publication", bundle: .module)
        }
    }
}

/// The route of a run scaled into the unit square, to draw it without a map: a flat projection corrected for latitude (a
/// degree of longitude shrinks toward the poles), centered, with proportions kept, and thinned to `maxPoints` points.
public enum ShareRoute {
    public static let maxPoints = 400

    /// The points in 0…1 on each axis, north at the top. Empty under two points or if they all coincide.
    public static func normalized(latitudes: [Double], longitudes: [Double], maxPoints: Int = maxPoints) -> [CGPoint] {
        let count = min(latitudes.count, longitudes.count)
        guard count >= 2, maxPoints >= 2 else { return [] }
        let meanLatitude = latitudes.prefix(count).reduce(0, +) / Double(count)
        let squeeze = cos(meanLatitude * .pi / 180)
        let step = max(1, Int((Double(count) / Double(maxPoints)).rounded(.up)))
        var indices = Array(stride(from: 0, to: count, by: step))
        if indices.last != count - 1 { indices.append(count - 1) }
        let raw = indices.map { CGPoint(x: longitudes[$0] * squeeze, y: -latitudes[$0]) }
        let xs = raw.map(\.x), ys = raw.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return [] }
        let span = max(maxX - minX, maxY - minY)
        guard span > 0 else { return [] }
        let offsetX = (span - (maxX - minX)) / 2
        let offsetY = (span - (maxY - minY)) / 2
        return raw.map { CGPoint(x: ($0.x - minX + offsetX) / span, y: ($0.y - minY + offsetY) / span) }
    }
}

/// The hypnogram of the card: the row names from top to bottom (« Éveil », « Paradoxal », « Léger », « Profond ») and the
/// slices of the night, each on its row, between 0 (falling asleep) and 1 (waking up).
public struct ShareCardHypnogram: Equatable, Sendable {
    public struct Bar: Equatable, Sendable {
        public var row: Int
        public var start: Double
        public var end: Double

        public init(row: Int, start: Double, end: Double) {
            self.row = row
            self.start = start
            self.end = end
        }
    }

    public var rows: [String]
    public var bars: [Bar]

    public init(rows: [String], bars: [Bar]) {
        self.rows = rows
        self.bars = bars
    }

    /// A dated slice of the night, on its row; `nil` for a stage the hypnogram does not show.
    public struct Segment: Sendable {
        public var row: Int?
        public var start: Date
        public var end: Date

        public init(row: Int?, start: Date, end: Date) {
            self.row = row
            self.start = start
            self.end = end
        }
    }

    /// The slices scaled between `from` and `to`; a slice outside the night, empty or on an unknown row is dropped, a slice
    /// that overflows is cut.
    public static func bars(of segments: [Segment], from: Date, to: Date, rowCount: Int) -> [Bar] {
        let span = to.timeIntervalSince(from)
        guard span > 0 else { return [] }
        return segments.compactMap { segment in
            guard let row = segment.row, (0..<rowCount).contains(row) else { return nil }
            let start = max(0, segment.start.timeIntervalSince(from) / span)
            let end = min(1, segment.end.timeIntervalSince(from) / span)
            return end > start ? Bar(row: row, start: start, end: end) : nil
        }
    }
}

/// A photo offered as a card background: its thumbnail for the choice, and the full image, read only if it is chosen.
public struct ShareCardPhoto: Identifiable, Sendable {
    public let id: UUID
    public let thumbnail: Data
    public let load: @Sendable () async -> Data?

    public init(id: UUID, thumbnail: Data, load: @escaping @Sendable () async -> Data?) {
        self.id = id
        self.thumbnail = thumbnail
        self.load = load
    }
}
