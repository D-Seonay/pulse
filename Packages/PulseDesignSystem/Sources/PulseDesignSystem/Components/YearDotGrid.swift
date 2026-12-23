import SwiftUI

/// The grid of a year, in the language of the attendance matrix: a column of seven dots per week (Monday at the top), the
/// radius of a dot gives the level of a day, from 0 (a faint dot, a day without a session) to 4. A day still to come
/// (negative level) is only a trace; a `nil` day (outside the period) is not drawn. The columns of `highlighted` (the
/// best streak) take the `highlight` color. `reveal` (0…1) sweeps the grid from left to right: the dots of a column grow
/// to their size as the wave passes (1: everything is drawn). Decorative: the view that places it says the numbers.
public struct YearDotGrid: View {
    /// The pitch of a column does not exceed this size: a short year does not stretch into big dots.
    nonisolated public static let maxPitch: CGFloat = 12

    private let weeks: [[Int?]]
    private let highlighted: Set<Int>
    private let ink: Color
    private let highlight: Color
    private let reveal: Double

    public init(weeks: [[Int?]], highlighted: Set<Int> = [], ink: Color = PulsePalette.ink, highlight: Color = PulsePalette.gold,
                reveal: Double = 1) {
        self.weeks = weeks
        self.highlighted = highlighted
        self.ink = ink
        self.highlight = highlight
        self.reveal = reveal
    }

    public var body: some View {
        Canvas { context, size in
            guard !weeks.isEmpty else { return }
            let pitch = Self.pitch(width: size.width, columns: weeks.count)
            var upcoming = Path()
            var faint = Path()
            var filled = Path()
            var accent = Path()
            for (column, week) in weeks.enumerated() {
                let scale = Self.revealScale(column: column, columns: weeks.count, reveal: reveal)
                guard scale > 0 else { continue }
                for (row, level) in week.prefix(7).enumerated() {
                    guard let level else { continue }
                    let center = CGPoint(x: pitch * (CGFloat(column) + 0.5), y: pitch * (CGFloat(row) + 0.5))
                    let radius = Self.radius(level: level, pitch: pitch) * scale
                    let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
                    if level < 0 {
                        upcoming.addPath(dot)
                    } else if level == 0 {
                        faint.addPath(dot)
                    } else if highlighted.contains(column) {
                        accent.addPath(dot)
                    } else {
                        filled.addPath(dot)
                    }
                }
            }
            context.fill(upcoming, with: .color(ink.opacity(0.16)))
            // A day without a session stays at 3:1 on the surface and the page, in both appearances.
            context.fill(faint, with: .color(ink.opacity(0.5)))
            context.fill(filled, with: .color(ink))
            context.fill(accent, with: .color(highlight))
        }
        .aspectRatio(CGFloat(max(weeks.count, 1)) / 7, contentMode: .fit)
        .frame(maxWidth: CGFloat(max(weeks.count, 1)) * Self.maxPitch)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The pitch of a column (and of a row): the width shared between the columns, at most `maxPitch`.
    nonisolated static func pitch(width: CGFloat, columns: Int) -> CGFloat {
        guard width.isFinite, width > 0, columns > 0 else { return 0 }
        return min(width / CGFloat(columns), maxPitch)
    }

    /// The size of a column (0…1) when the sweep is at `reveal`: a wave a few columns wide crosses the grid, each column
    /// grows while it passes; everything is at 1 when `reveal` is 1.
    nonisolated static func revealScale(column: Int, columns: Int, reveal: Double) -> CGFloat {
        guard reveal < 1 else { return 1 }
        let width = 8.0
        let front = max(reveal, 0) * (Double(columns) + width)
        return CGFloat(min(max((front - Double(column)) / width, 0), 1))
    }

    /// The radius of a dot: a faint dot at 0, then bigger and bigger up to level 4, which almost touches its neighbors.
    nonisolated static func radius(level: Int, pitch: CGFloat) -> CGFloat {
        let shares: [CGFloat] = [0.16, 0.24, 0.31, 0.38, 0.45]
        return pitch * shares[min(max(level, 0), shares.count - 1)]
    }
}

#Preview {
    YearDotGrid(weeks: (0..<53).map { week in (0..<7).map { day in week == 0 && day < 3 ? nil : (week * 7 + day) % 5 } },
                highlighted: Set(10..<22))
        .padding()
        .background(PulsePalette.surface)
}
