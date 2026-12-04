import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

// MARK: - Records récents

/// Les 10 derniers records battus, une ligne par exercice et par séance, groupées sous « Aujourd'hui », « Hier », « Il y a N j »
/// ou la date. Chaque ligne donne le critère principal, sa valeur et le gain sur le meilleur résultat d'avant la séance (ou
/// « 🏆 premier »), puis les autres critères battus en pastilles ; elle ouvre la fiche de l'exercice.
struct RecentRecordsCard: View {
    let days: [RecentRecordDay]
    let window: StatsWindow
    let open: (ExerciseReference) -> Void

    var body: some View {
        StatsChartCard(title: String(localized: "Records récents", bundle: .module)) {
            if days.isEmpty {
                StatsEmptyNote(reason: String(localized: """
                    aucun record battu : un record se bat sur un exercice déjà fait au moins une fois
                    """, bundle: .module))
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(days) { day in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(StatsText.recentDayTitle(day.date, calendar: window.calendar, today: window.today))
                                .pulseEyebrow()
                                .accessibilityLabel(StatsText.recentDaySpoken(day.date, calendar: window.calendar,
                                                                              today: window.today))
                                .accessibilityAddTraits(.isHeader)
                            ForEach(day.lines) { line in
                                RecentRecordRow(line: line, open: open)
                                if line.id != day.lines.last?.id {
                                    Divider().overlay(PulsePalette.line)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Un record récent : le nom (2 lignes au plus) et le critère principal à gauche, la valeur et le gain à droite, les pastilles
/// dessous.
private struct RecentRecordRow: View {
    let line: RecentRecordLine
    let open: (ExerciseReference) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button {
            open(line.exercise)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PulsePalette.text)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .multilineTextAlignment(.leading)
                        Text(StatsText.criterionTitle(line.main.criterion, loadKind: line.loadKind))
                            .font(.caption)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text(StatsText.criterionValue(line.main))
                            .font(PulseFont.value(.headline))
                            .foregroundStyle(PulsePalette.text)
                        gain
                    }
                }
                if !line.pills.isEmpty {
                    PillsFlow(texts: line.pills.map { StatsText.pillText($0, loadKind: line.loadKind) })
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.recentRecordSpoken(line))
        .accessibilityHint(String(localized: "Ouvre la progression de l'exercice", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }

    /// « +2,5 kg » ; « 🏆 premier » sans résultat d'avant sur ce critère.
    @ViewBuilder private var gain: some View {
        if let gain = StatsText.gainText(line.main) {
            Text(gain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.gold)
        } else {
            Label(StatsText.firstRecordMark, systemImage: "trophy.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(PulsePalette.gold)
                .labelStyle(.titleAndIcon)
        }
    }
}

/// Les pastilles d'une ligne, qui passent à la ligne quand elles ne tiennent pas.
private struct PillsFlow: View {
    let texts: [String]

    var body: some View {
        PillsLayout(spacing: 6) {
            ForEach(texts, id: \.self) { text in
                Text(text)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(PulsePalette.ink.opacity(0.06), in: Capsule())
            }
        }
    }
}

/// Une disposition en lignes : les éléments se suivent et passent à la ligne au bord. Un élément plus large que la ligne
/// (grandes tailles de texte) est remesuré à sa largeur : son texte passe à la ligne au lieu d'être tronqué.
private struct PillsLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = size(of: subviews[index], width: bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = size(of: subviews[index], width: width)
            let itemWidth = size.width
            let needed = current.indices.isEmpty ? itemWidth : current.width + spacing + itemWidth
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? itemWidth : current.width + spacing + itemWidth
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }

    /// La taille idéale de l'élément ; s'il dépasse `width`, celle qu'il prend à cette largeur, plus haute.
    private func size(of subview: LayoutSubview, width: CGFloat) -> CGSize {
        let ideal = subview.sizeThatFits(.unspecified)
        guard ideal.width > width, width.isFinite else { return ideal }
        let wrapped = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: min(wrapped.width, width), height: wrapped.height)
    }
}
