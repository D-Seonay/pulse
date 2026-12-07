import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La vue Muscles (spec M7 §8) : la carte de chaleur face et dos et une barre en trame par muscle travaillé, ceux des groupes
/// peu sollicités dans la couleur signal et nommés d'une ligne sous la liste, puis l'équilibre pousser / tirer et haut / bas.
struct MusclesSection: View {
    let muscles: MuscleStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            MuscleMapCard(muscles: muscles, window: window)
            BalanceCard(muscles: muscles)
        }
    }
}

// MARK: - Carte et séries par muscle

/// La carte de chaleur face et dos, puis une ligne par muscle : son nom, une barre en trame proportionnelle au plus travaillé
/// et son nombre de séries pondérées, du plus au moins sollicité. Sous la liste, une ligne calme nomme les peu sollicités.
private struct MuscleMapCard: View {
    let muscles: MuscleStats
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var mapHeight: CGFloat = 200
    @ScaledMetric(relativeTo: .subheadline) private var flagDot: CGFloat = 6
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let rows = MuscleRows.rows(weights: muscles.weights, neglected: muscles.neglected)
        StatsChartCard(title: String(localized: "Séries par muscle", bundle: .module), trailing: sessionsText) {
            if rows.isEmpty {
                StatsEmptyNote(reason: emptyReason)
            } else {
                MuscleMapView(levels: MuscleIntensity.levels(weights: muscles.weights),
                              label: StatsText.mapSummary(top: muscles.top, period: window.period), height: mapHeight)
                    .frame(maxWidth: .infinity)
                list(rows)
                // Sous 30 jours ou sans séance chaque semaine, aucune ligne : ni groupe délaissé, ni faux « tout va bien ».
                if let names = MuscleRows.lowNames(muscles.neglected) {
                    Divider().overlay(PulsePalette.line)
                    lowLine(names)
                }
            }
        }
    }

    @ViewBuilder
    private func list(_ rows: [MuscleRow]) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // Aux très grandes tailles, le nom et le nombre sur une ligne, la barre dessous.
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            name(row)
                            Spacer(minLength: 8)
                            count(row)
                        }
                        bar(row)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(MuscleRows.spoken(row))
                }
            }
        } else {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(rows) { row in
                    GridRow {
                        name(row)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        bar(row)
                        count(row)
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(MuscleRows.spoken(row))
                }
            }
        }
    }

    private func name(_ row: MuscleRow) -> some View {
        Text(row.muscle.localizedName)
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text)
    }

    /// La barre : à l'encre, ou dans la couleur signal pour un muscle peu sollicité (le mot est écrit sous la liste).
    private func bar(_ row: MuscleRow) -> some View {
        DotBar(fraction: row.fraction, color: row.isLow ? PulsePalette.signal : PulsePalette.ink)
            .frame(maxWidth: .infinity)
    }

    private func count(_ row: MuscleRow) -> some View {
        Text(PulseFormat.decimal(row.sets, maxFractionDigits: 1))
            .font(PulseFont.value(.subheadline, weight: .regular))
            .foregroundStyle(PulsePalette.text2)
    }

    /// « ● Peu sollicités sur 30 jours : pectoraux et abdominaux. » : un point signal, le fait en gras, les noms à la suite.
    private func lowLine(_ names: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(PulsePalette.signal)
                .frame(width: flagDot, height: flagDot)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + flagDot * 0.3 }
                .accessibilityHidden(true)
            (Text(MuscleRows.lowLead(period: window.period)).fontWeight(.semibold).foregroundStyle(PulsePalette.text)
                + Text(" \(names).").foregroundStyle(PulsePalette.text2))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var sessionsText: String? {
        switch muscles.strengthSessions {
        case 0: nil
        case 1: String(localized: "1 séance", bundle: .module)
        case let count: String(localized: "\(count) séances", bundle: .module)
        }
    }

    private var emptyReason: String {
        muscles.strengthSessions == 0
            ? String(localized: "aucune séance de musculation terminée sur la période", bundle: .module)
            : String(localized: "aucune série de travail d'un exercice connu sur la période", bundle: .module)
    }
}

// MARK: - Équilibre

/// Pousser / tirer et haut / bas : les séries de travail de chaque côté et le verdict, en signal hors de 0,67 – 1,5.
private struct BalanceCard: View {
    let muscles: MuscleStats

    var body: some View {
        StatsChartCard(title: String(localized: "Équilibre", bundle: .module)) {
            VStack(alignment: .leading, spacing: 10) {
                BalanceRow(title: String(localized: "Pousser / tirer", bundle: .module),
                           spokenTitle: String(localized: "Pousser et tirer", bundle: .module),
                           first: muscles.push, second: muscles.pull, isUnbalanced: muscles.isPushPullUnbalanced,
                           emptyReason: String(localized: "aucune série de poussée ni de tirage sur la période", bundle: .module),
                           firstMissing: String(localized: "aucune série de poussée", bundle: .module),
                           secondMissing: String(localized: "aucune série de tirage", bundle: .module))
                BalanceRow(title: String(localized: "Haut / bas", bundle: .module),
                           spokenTitle: String(localized: "Haut et bas du corps", bundle: .module),
                           first: muscles.upper, second: muscles.lower, isUnbalanced: muscles.isUpperLowerUnbalanced,
                           emptyReason: String(localized: "aucune série du haut ni du bas du corps sur la période",
                                               bundle: .module),
                           firstMissing: String(localized: "aucune série du haut du corps", bundle: .module),
                           secondMissing: String(localized: "aucune série du bas du corps", bundle: .module))
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(PulsePalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// « Séries de travail, tronc exclu ; équilibré de 0,67 à 1,5. »
    private var footnote: String {
        let low = PulseFormat.decimal(MuscleStats.balanceRange.lowerBound, maxFractionDigits: 2)
        let high = PulseFormat.decimal(MuscleStats.balanceRange.upperBound, maxFractionDigits: 2)
        return String(localized: "Séries de travail, tronc exclu ; équilibré de \(low) à \(high).", bundle: .module)
    }
}

/// Une ligne d'équilibre : le titre à gauche, « 18 / 9 » et « équilibré » ou « déséquilibré » à droite ; sans série d'aucun
/// côté, « Pas assez de données ». Le verdict est un mot écrit : la couleur signal ne porte jamais seule l'information.
/// VoiceOver dit aussi le rapport.
private struct BalanceRow: View {
    let title: String
    let spokenTitle: String
    let first: Int
    let second: Int
    let isUnbalanced: Bool
    let emptyReason: String
    let firstMissing: String
    let secondMissing: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let isEmpty = first == 0 && second == 0
        let layout = isLarge || isEmpty
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text)
            if isEmpty {
                StatsEmptyNote(reason: emptyReason)
            } else {
                if !isLarge { Spacer(minLength: 8) }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(first) / \(second)")
                        .font(PulseFont.value(.subheadline, weight: .semibold))
                        .foregroundStyle(PulsePalette.text)
                    Text(isUnbalanced ? String(localized: "déséquilibré", bundle: .module)
                        : String(localized: "équilibré", bundle: .module))
                        .font(.footnote.weight(isUnbalanced ? .semibold : .regular))
                        .foregroundStyle(isUnbalanced ? PulsePalette.signal : PulsePalette.text2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.balanceSpoken(title: spokenTitle, first: first, second: second, isUnbalanced: isUnbalanced,
                                                    emptyReason: emptyReason, firstMissing: firstMissing,
                                                    secondMissing: secondMissing))
    }
}

#if DEBUG
#Preview("Muscles, 30 jours") {
    StatsSectionPreview(period: .month) { snapshot, window in MusclesSection(muscles: snapshot.muscles, window: window) }
}

#Preview("Muscles, 7 jours") {
    StatsSectionPreview(period: .week) { snapshot, window in MusclesSection(muscles: snapshot.muscles, window: window) }
}

#Preview("Muscles, sans historique") {
    StatsSectionPreview(withHistory: false) { snapshot, window in MusclesSection(muscles: snapshot.muscles, window: window) }
}

#Preview("Muscles, accessibilité 3") {
    StatsSectionPreview(period: .month) { snapshot, window in MusclesSection(muscles: snapshot.muscles, window: window) }
        .dynamicTypeSize(.accessibility3)
}
#endif
