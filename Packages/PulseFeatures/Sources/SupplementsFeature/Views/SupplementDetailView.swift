import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// A supplement's detail screen, pushed from the Supplements screen: its dose and today's state with « Pris », how it is
/// taken, its stock, its 30-day regularity day by day, its latest intakes and its advice. « Prise passée » notes a forgotten
/// day of the last 30, and a long press on an intake deletes it. « Modifier » opens the form; archived (from here or from the
/// form), it leaves the list and the detail screen closes.
public struct SupplementDetailView: View {
    private let model: SupplementsModel
    private let supplementID: UUID
    @State private var history: SupplementHistory?
    @State private var archiving: Supplement?
    @State private var isNotingPastIntake = false
    @State private var takes = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(model: SupplementsModel, supplementID: UUID) {
        self.model = model
        self.supplementID = supplementID
    }

    private var calendar: Calendar { model.environment.calendar }

    public var body: some View {
        let supplement = model.supplement(id: supplementID)
        ScrollView {
            VStack(spacing: PulseMetrics.spacing) {
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let supplement {
                    content(supplement)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(supplement?.name ?? "")
        .pulseInlineTitle()
        .toolbar {
            if let supplement {
                ToolbarItem(placement: .primaryAction) {
                    Button(String(localized: "Modifier", bundle: .module)) { model.edit(supplement) }
                        .accessibilityIdentifier(SupplementsIdentifiers.detailEdit)
                }
            }
        }
        .supplementEditor(model, isActive: true)
        .supplementArchiveConfirmation($archiving) { target in
            Task { await model.archive(target) }
        }
        .sheet(isPresented: $isNotingPastIntake) {
            if let supplement {
                NavigationStack {
                    SupplementPastIntakeSheet(model: model, supplement: supplement, history: history)
                }
            }
        }
        // Archived or gone (another window, iCloud): nothing left to show.
        .onChange(of: supplement == nil) { _, isGone in
            if isGone && model.hasLoaded { dismiss() }
        }
        // An intake, an uncheck or an edit changes the overview: the history follows. A read replaced by a more recent one
        // (« Pris » then « Annuler la prise ») is canceled: arriving late, it does not overwrite the new one (#291). An intake
        // noted afterwards or deleted may leave the overview as it was: `intakeEdits` reads the history again.
        .task(id: HistoryTrigger(overview: model.overview, intakeEdits: model.intakeEdits)) {
            let fresh = await model.history(for: supplementID)
            guard !Task.isCancelled, let fresh else { return }
            history = fresh
        }
    }

    @ViewBuilder
    private func content(_ supplement: Supplement) -> some View {
        let item = model.item(for: supplement.id)
        header(supplement, item: item)
        if let item, let advice = SupplementCatalog.advice(for: item) {
            adviceCard(advice)
        }
        intakeSection(supplement, item: item)
        if supplement.stockDoses != nil { SupplementStockSection(supplement: supplement) }
        SupplementRegularitySection(regularity: model.overview.regularity[supplement.id], history: history)
        SupplementIntakesSection(history: history, unit: supplement.unit, calendar: calendar,
                                 onAdd: { isNotingPastIntake = true },
                                 onDelete: { intake in Task { await model.deleteIntake(intake) } })
        Button(String(localized: "Archiver", bundle: .module), role: .destructive) { archiving = supplement }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityIdentifier(SupplementsIdentifiers.detailArchive)
            .padding(.top, 8)
    }

    // MARK: Header

    private func header(_ supplement: Supplement, item: SupplementDueItem?) -> some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconChip(systemName: "pills", tone: .accent, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SupplementText.dose(of: supplement))
                            .font(PulseFont.value(.title))
                            .foregroundStyle(PulsePalette.text)
                        Text(SupplementLabels.form(supplement.form))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                        if let ratio = supplement.dosePerKg {
                            Text(perKgText(ratio: ratio, unit: supplement.unit))
                                .font(.footnote)
                                .foregroundStyle(PulsePalette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(headerSpoken(supplement))
                Divider().overlay(PulsePalette.line)
                todayRow(item)
            }
        }
        .sensoryFeedback(.success, trigger: takes)
    }

    /// « 75 kg × 0,1 g/kg = 7,5 g », or the ratio alone when no weight is known.
    private func perKgText(ratio: Double, unit: DoseUnit) -> String {
        SupplementText.perKgPreview(ratio: ratio, unit: unit, weightKg: model.weightKg, units: .current)
            ?? SupplementText.ratio(ratio, unit: unit)
    }

    private func headerSpoken(_ supplement: Supplement) -> String {
        [SupplementLabels.doseSpoken(supplement.dose, unit: supplement.unit), SupplementLabels.form(supplement.form)]
            .joined(separator: ", ")
    }

    /// « Aujourd'hui », today's state, and « Pris » or « Annuler la prise » when the supplement is due. At accessibility sizes,
    /// the button goes under the state, like the « Prochaine prise » row: side by side, both were squeezed mid-word.
    private func todayRow(_ item: SupplementDueItem?) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Aujourd'hui", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                Text(SupplementsModel.todayStatus(item, calendar: calendar))
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let item {
                Button { toggle(item) } label: {
                    if item.isTaken {
                        Text(String(localized: "Annuler la prise", bundle: .module))
                    } else {
                        Label(String(localized: "Pris", bundle: .module), systemImage: "checkmark")
                    }
                }
                .buttonStyle(PillButtonStyle(prominent: !item.isTaken))
                .accessibilityLabel(item.isTaken
                    ? String(localized: "Annuler la prise : \(item.supplement.name)", bundle: .module)
                    : String(localized: "Marquer comme pris : \(item.supplement.name)", bundle: .module))
                .accessibilityIdentifier(SupplementsIdentifiers.detailTake)
            }
        }
    }

    private func toggle(_ item: SupplementDueItem) {
        Task {
            await model.toggle(item)
            if !item.isTaken, model.item(for: item.supplement.id)?.isTaken == true { takes += 1 }
        }
    }

    private func adviceCard(_ advice: SupplementAdvice) -> some View {
        ObsidianCard {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(advice.title).font(.subheadline.weight(.semibold)).foregroundStyle(PulsePalette.text)
                    Text(advice.text).font(.footnote).foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: "lightbulb").foregroundStyle(PulsePalette.text2)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Intake

    private func intakeSection(_ supplement: Supplement, item: SupplementDueItem?) -> some View {
        VStack(spacing: 8) {
            PulseSectionHeader(String(localized: "Prise", bundle: .module))
            ObsidianCard {
                VStack(spacing: 12) {
                    fact(String(localized: "Moment", bundle: .module), SupplementsModel.scheduleText(supplement, item: item),
                         icon: SupplementLabels.timingIcon(supplement.timing))
                    fact(String(localized: "Jours", bundle: .module), SupplementsModel.daysText(supplement), icon: "calendar")
                    fact(String(localized: "Rappel", bundle: .module), SupplementsModel.reminderText(supplement.reminderEnabled),
                         icon: supplement.reminderEnabled ? "bell" : "bell.slash")
                    fact(String(localized: "Apple Santé", bundle: .module), SupplementLabels.healthType(supplement.healthType),
                         icon: "heart")
                }
            }
        }
    }

    private func fact(_ title: String, _ value: String, icon: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                factTitle(title, icon: icon)
                Spacer(minLength: 12)
                factValue(value).multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                factTitle(title, icon: icon)
                factValue(value)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private func factTitle(_ title: String, icon: String) -> some View {
        Label {
            Text(title).foregroundStyle(PulsePalette.text2)
        } icon: {
            Image(systemName: icon).foregroundStyle(PulsePalette.muted)
        }
        .font(.subheadline)
    }

    private func factValue(_ value: String) -> some View {
        Text(value)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PulsePalette.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What reads the detail screen's history again: a new overview, or an intake noted afterwards or deleted.
private struct HistoryTrigger: Equatable {
    let overview: SupplementOverview
    let intakeEdits: Int
}
