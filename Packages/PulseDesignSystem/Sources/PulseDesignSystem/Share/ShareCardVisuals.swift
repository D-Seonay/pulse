import SwiftUI

extension ShareCardContent.Visual {
    var isHero: Bool {
        if case .hero = self { return true }
        return false
    }

    /// One figure at the center, with or without a trophy: it stays on a photo (veiled), and takes its own height without a background.
    var isFigure: Bool {
        switch self {
        case .hero, .figure: true
        case .none, .muscles, .route, .hypnogram, .yearGrid: false
        }
    }
}

/// The figure of a record, very large and thin, under its mono label.
struct ShareHeroView: View {
    let value: String
    let label: String
    let ink: Color
    let muted: Color
    let isStory: Bool
    var weight: Font.Weight = .thin

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .font(.system(size: isStory ? 26 : 20))
                .foregroundStyle(Color(PulsePalette.goldRGBA))
            Text(value)
                .font(.system(size: isStory ? 104 : 80, weight: weight).monospacedDigit())
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A figure of the year recap, very large and thin, without a trophy: the number large, its optional unit small
/// (« 412,3 » and « t »), its mono label under it.
struct ShareFigureView: View {
    let value: String
    let label: String
    let ink: Color
    let muted: Color
    let isStory: Bool
    var weight: Font.Weight = .thin

    var body: some View {
        VStack(spacing: 10) {
            figure
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var figure: Text {
        let size: CGFloat = isStory ? 112 : 84
        var result = AttributedString()
        for (index, part) in ValueUnitText.parts(value).enumerated() {
            if index > 0 { result.append(AttributedString("\u{00A0}")) }
            var run = AttributedString(part.text)
            run.font = part.isUnit ? .system(size: size * 0.28, weight: .light) : .system(size: size, weight: weight).monospacedDigit()
            result.append(run)
        }
        return Text(result)
    }
}

/// The hypnogram of the card, as on the Night screen: the row names on the left, a hairline per row, each slice as a thin
/// bar on its row, and a vertical line joining one slice to the next.
struct ShareHypnogramView: View {
    let hypnogram: ShareCardHypnogram
    let ink: Color
    let muted: Color
    let line: Color

    private static let labelWidth: CGFloat = 78
    private static let barHeight: CGFloat = 9

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 0) {
                ForEach(Array(hypnogram.rows.enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
            .frame(width: Self.labelWidth)
            Canvas { context, size in
                draw(in: &context, size: size)
            }
        }
        .frame(maxHeight: 200)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let count = hypnogram.rows.count
        guard count > 0, size.width > 0 else { return }
        let rowHeight = size.height / CGFloat(count)
        func centerY(_ row: Int) -> CGFloat { (CGFloat(row) + 0.5) * rowHeight }
        for row in 0..<count {
            context.fill(Path(CGRect(x: 0, y: centerY(row) - 0.5, width: size.width, height: 1)), with: .color(line))
        }
        let bars = hypnogram.bars.sorted { $0.start < $1.start }
        var links = Path()
        for (previous, next) in zip(bars, bars.dropFirst()) where previous.row != next.row {
            let x = next.start * size.width
            links.move(to: CGPoint(x: x, y: centerY(previous.row)))
            links.addLine(to: CGPoint(x: x, y: centerY(next.row)))
        }
        context.stroke(links, with: .color(ink.opacity(0.35)), lineWidth: 1.5)
        for bar in bars {
            let rect = CGRect(x: bar.start * size.width, y: centerY(bar.row) - Self.barHeight / 2,
                              width: max(2, (bar.end - bar.start) * size.width), height: Self.barHeight)
            let opacity = Self.opacity(row: bar.row, of: count)
            context.fill(Path(roundedRect: rect, cornerRadius: Self.barHeight / 2), with: .color(ink.opacity(opacity)))
        }
    }

    /// From the lightest (awake, at the top) to the most inked (deep, at the bottom): depth reads as contrast.
    static func opacity(row: Int, of count: Int) -> Double {
        guard count > 1 else { return 1 }
        return 0.45 + 0.55 * Double(row) / Double(count - 1)
    }
}

/// The photo background: the image full frame, darkened at the top and especially at the bottom so the white text stays
/// readable, and a light halftone on the dark part, the signature of the card.
struct SharePhotoBackground: View {
    let photo: CGImage
    let size: CGSize
    let paper: Color
    let ink: Color
    /// An even veil over the whole photo, when text sits in its middle (the figure of a record).
    var isVeiled = false

    var body: some View {
        ZStack {
            Image(decorative: photo, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
            if isVeiled { paper.opacity(0.5) }
            LinearGradient(stops: [.init(color: paper.opacity(0.6), location: 0),
                                   .init(color: paper.opacity(0), location: 0.28),
                                   .init(color: paper.opacity(0.1), location: 0.38),
                                   .init(color: paper.opacity(0.8), location: 0.56),
                                   .init(color: paper.opacity(0.94), location: 0.75),
                                   .init(color: paper.opacity(0.97), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            HalftoneField(spacing: 6, color: ink.opacity(0.12)) { point in
                max(0, min(1, (Double(point.y) - 0.55) * 2.2))
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
