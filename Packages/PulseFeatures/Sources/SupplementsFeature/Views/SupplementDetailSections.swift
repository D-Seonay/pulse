import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// « Stock » of the detail screen: the remaining doses, how long they last (« environ 5 semaines »), the alert threshold,
/// the bar and « À racheter » at low stock.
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

/// « Régularité, 30 jours » of the detail screen: the rate, the days taken out of the days due, and the 30 days one by one.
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

/// « Dernières prises » of the detail screen: the seven most recent of the last 30 days (the regularity strip shows the rest),
/// day, time and dose. « Prise passée » notes a forgotten day; a long press on a row (or the VoiceOver action) deletes it.
struct SupplementIntakesSection: View {
    static let shownIntakes = 7
    /// `nil` until the history is read.
    let history: SupplementHistory?
    let unit: DoseUnit
    let calendar: Calendar
    let onAdd: () -> Void
    let onDelete: (SupplementIntake) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let intakes = Array((history?.intakes ?? []).prefix(Self.shownIntakes))
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Dernières prises", bundle: .module)) {
                Button(action: onAdd) {
                    Label(String(localized: "Prise passée", bundle: .module), systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(history == nil)
                .accessibilityLabel(String(localized: "Noter une prise passée", bundle: .module))
                .accessibilityIdentifier(SupplementsIdentifiers.detailPastIntake)
            }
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

    /// The day, the time and the dose on one line; at accessibility sizes the day goes above, so it is not squeezed letter by letter.
    private func row(_ intake: SupplementIntake) -> some View {
        let day = Text(SupplementsModel.intakeDayText(intake.takenAt, calendar: calendar))
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text)
        let time = Text(SupplementsModel.time(of: intake.takenAt, calendar: calendar))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(PulsePalette.text2)
        let dose = Text(SupplementText.dose(intake.dose, unit: unit))
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(PulsePalette.text)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    day
                    HStack(spacing: 10) {
                        time
                        Spacer(minLength: 8)
                        dose
                    }
                }
            } else {
                HStack(spacing: 10) {
                    day
                    Spacer(minLength: 8)
                    time
                    dose.frame(minWidth: 64, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SupplementsModel.intakeSpoken(intake, unit: unit, calendar: calendar))
        .contentShape(Rectangle())
        .contextMenu {
            Button(String(localized: "Supprimer la prise", bundle: .module), systemImage: "trash", role: .destructive) {
                onDelete(intake)
            }
        }
        .accessibilityAction(named: Text(String(localized: "Supprimer la prise", bundle: .module))) { onDelete(intake) }
    }
}

/// A supplement's last 30 days, one stroke per day, from oldest to today: solid when taken, outlined when it was due and
/// was not taken, barely marked when it was not due. The legend is below; VoiceOver reads the regularity above, not the 30
/// strokes.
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
            // Not due, or today and not yet taken: this is not a miss.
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

/// The bar of a value from 0 to 1, on the track background.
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
    /// A supplement's form, opened by `model.editor`. The Supplements screen and the detail screen each carry it: only the
    /// foreground screen (`isActive`) presents it.
    func supplementEditor(_ model: SupplementsModel, isActive: Bool) -> some View {
        let editor = Binding(get: { isActive ? model.editor : nil }, set: { model.editor = $0 })
        return sheet(item: editor) { editor in
            NavigationStack {
                SupplementFormView(model: model, editing: editor.supplement)
            }
        }
    }
}
