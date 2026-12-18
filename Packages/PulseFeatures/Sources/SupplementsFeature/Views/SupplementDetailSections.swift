import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// « Stock » de la fiche : les doses restantes, how long they last (« environ 5 semaines »), le seuil d'alerte, la barre et
/// « À racheter » au stock bas.
struct SupplementStockSection: View {
    let supplement: Supplement

    var body: some View {
        let stock = supplement.stockDoses ?? 0
        let tint = supplement.isLowOnStock ? PulsePalette.bad : PulsePalette.text
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Stock", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SupplementsModel.stockText(stock))
                                .font(PulseFont.value(.title2))
                                .foregroundStyle(tint)
                            if let duration = SupplementsModel.stockDurationText(supplement) {
                                Text(duration)
                                    .font(.footnote)
                                    .foregroundStyle(PulsePalette.text2)
                            }
                        }
                        Spacer(minLength: 8)
                        if let threshold = SupplementsModel.thresholdText(supplement) {
                            Text(threshold)
                                .font(.footnote)
                                .foregroundStyle(PulsePalette.text2)
                        }
                    }
                    SupplementTrack(fraction: SupplementsView.stockFraction(stock, threshold: supplement.lowStockThreshold),
                                    tint: tint)
                    if supplement.isLowOnStock {
                        Text(String(localized: "À racheter", bundle: .module))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(PulsePalette.bad)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// « Régularité, 30 jours » de la fiche : le taux, les jours pris sur les jours prévus, et les 30 jours un par un.
struct SupplementRegularitySection: View {
    let regularity: SupplementRegularity?
    let history: SupplementHistory?

    var body: some View {
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Régularité, 30 jours", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(SupplementsModel.rateText(regularity))
                            .font(PulseFont.value(.title2))
                            .foregroundStyle(PulsePalette.text)
                        Text(SupplementsModel.regularityDetail(regularity))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "Régularité, 30 jours", bundle: .module))
                    .accessibilityValue("\(SupplementsModel.rateSpoken(regularity)), \(SupplementsModel.regularityDetail(regularity))")
                    if let history, !history.days.isEmpty {
                        SupplementDayStrip(days: history.days)
                    }
                }
            }
        }
    }
}

/// « Dernières prises » de la fiche : the seven most recent of the last 30 days (the regularity strip shows the rest), jour,
/// heure et dose.
struct SupplementIntakesSection: View {
    static let shownIntakes = 7
    /// `nil` tant que l'historique n'est pas lu.
    let history: SupplementHistory?
    let unit: DoseUnit
    let calendar: Calendar

    var body: some View {
        let intakes = Array((history?.intakes ?? []).prefix(Self.shownIntakes))
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Dernières prises", bundle: .module))
            ObsidianCard {
                VStack(spacing: 10) {
                    if history == nil {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                    } else if intakes.isEmpty {
                        Text(String(localized: "Aucune prise ces 30 derniers jours.", bundle: .module))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ForEach(intakes) { intake in
                            row(intake)
                            if intake.id != intakes.last?.id { Divider().overlay(PulsePalette.line) }
                        }
                    }
                }
            }
        }
    }

    private func row(_ intake: SupplementIntake) -> some View {
        HStack(spacing: 10) {
            Text(SupplementsModel.intakeDayText(intake.takenAt, calendar: calendar))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text)
            Spacer(minLength: 8)
            Text(SupplementsModel.time(of: intake.takenAt, calendar: calendar))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(PulsePalette.text2)
            Text(SupplementText.dose(intake.dose, unit: unit))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(PulsePalette.text)
                .frame(minWidth: 64, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SupplementsModel.intakeSpoken(intake, unit: unit, calendar: calendar))
    }
}

/// Les 30 derniers jours d'un complément, un trait par jour, du plus ancien à aujourd'hui : plein quand il est pris, cerclé
/// quand il était prévu et ne l'a pas été, à peine marqué quand il n'était pas prévu. La légende dessous ; VoiceOver lit la
/// régularité au-dessus, pas les 30 traits.
struct SupplementDayStrip: View {
    let days: [SupplementHistory.Day]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                ForEach(days) { day in
                    cell(day)
                }
            }
            .frame(height: 22)
            HStack(spacing: 14) {
                legend(String(localized: "Pris", bundle: .module)) { Capsule().fill(PulsePalette.text) }
                legend(String(localized: "Oublié", bundle: .module)) {
                    Capsule().strokeBorder(PulsePalette.muted, lineWidth: 1.5)
                }
                legend(String(localized: "Pas prévu", bundle: .module)) { Capsule().fill(PulsePalette.surface2) }
                Spacer(minLength: 0)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ day: SupplementHistory.Day) -> some View {
        if day.isTaken {
            Capsule().fill(PulsePalette.text)
        } else if day.isDue && day.id != days.last?.id {
            Capsule().strokeBorder(PulsePalette.muted, lineWidth: 1.5)
        } else {
            // Pas prévu, ou aujourd'hui pas encore pris : ce n'est pas un oubli.
            Capsule().fill(PulsePalette.surface2)
        }
    }

    private func legend<Mark: View>(_ title: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 5) {
            mark().frame(width: 6, height: 12)
            Text(title).font(.caption).foregroundStyle(PulsePalette.text2)
        }
    }
}

/// La barre d'une valeur de 0 à 1, sur le fond des pistes.
struct SupplementTrack: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(PulsePalette.surface2)
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: proxy.size.width * min(1, max(0, fraction)))
                }
        }
        .frame(height: 8)
    }
}

extension View {
    /// Le formulaire d'un complément, ouvert par `model.editor`. L'écran Compléments et la fiche le portent chacun : seul l'écran
    /// au premier plan (`isActive`) le présente.
    func supplementEditor(_ model: SupplementsModel, isActive: Bool) -> some View {
        let editor = Binding(get: { isActive ? model.editor : nil }, set: { model.editor = $0 })
        return sheet(item: editor) { editor in
            NavigationStack {
                SupplementFormView(model: model, editing: editor.supplement)
            }
        }
    }
}
