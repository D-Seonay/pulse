import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// The plate calculator (spec M4 §19.2): the current set's load, the loaded bar and the plates per side. On an
/// impossible load, the two nearest feasible loads, which a tap applies. ±2.5 kg (±5 lb in pounds) changes the remaining
/// working sets of the exercise. Everything is computed in the displayed unit, so that plates in pounds come out
/// right; loads stay stored in kilos. At the bottom, chips change the exercise's bar (remembered for it, issue
/// #153) and the available plates are saved in the profile; the weight of each bar is set in Settings.
struct PlateCalculatorSheet: View {
    /// The plates offered, in the displayed unit: in kilos, then in pounds.
    nonisolated static let kilogramPlateChoices: [Double] = [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5]
    nonisolated static let poundPlateChoices: [Double] = [45, 35, 25, 10, 5, 2.5, 1.25]

    let model: LiveSessionModel
    let exerciseID: UUID
    @State private var bar: BarType?
    @State private var setup: BarSetup?
    @State private var plates: Set<Double> = []
    @State private var hasLoaded = false
    @State private var saveFailed = false
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 52
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                    if let exercise {
                        loadCard(exercise)
                    }
                    settings
                }
                .padding(PulseMetrics.spacing)
            }
            .background(PulsePalette.background)
            .navigationTitle(String(localized: "Disques", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Fermer", bundle: .module)) { dismiss() }
                }
            }
        }
        .task { await load() }
        // Like the live screen and its library: the session stays black (spec M4 §14.2).
        .preferredColorScheme(.dark)
    }

    // MARK: Load

    private var exercise: LiveExercise? {
        model.session.exercises.first { $0.id == exerciseID }
    }

    /// The load of the first working set not yet validated; failing that, the one of the last set.
    private func currentLoad(of exercise: LiveExercise) -> Double? {
        let working = exercise.sets.filter { $0.setType != .warmup }
        let current = working.first { $0.completedAt == nil } ?? working.last
        return current.flatMap { $0.weightKg ?? $0.proposed.weightKg }
    }

    private func loadCard(_ exercise: LiveExercise) -> some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(String(localized: "Série en cours", bundle: .module))
                    .pulseEyebrow()
                if let load = currentLoad(of: exercise) {
                    loaded(load, exercise: exercise)
                } else {
                    Text(String(localized: "Saisis une charge pour voir les disques.", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
        }
    }

    private func result(for load: Double) -> PlateResult {
        PlateCalculator.load(targetKg: load, barKg: barKg, availablePlatesKg: Array(plates), units: .current)
    }

    /// The weight of the chosen bar; 20 kg as long as nothing is read.
    private var barKg: Double {
        guard let setup else { return BarType.olympic.defaultWeightKg }
        return setup.weight(of: bar ?? setup.bar)
    }

    /// Applies a load to the remaining sets, then says the new load and its plates.
    private func apply(_ load: Double, exercise: LiveExercise) async {
        await model.setRemainingLoad(load, exercise: exercise.id)
        guard let updated = self.exercise, let current = currentLoad(of: updated) else { return }
        PulseAnnouncement.post(Self.loadAnnouncement(load: current, result: result(for: current)))
    }

    @ViewBuilder
    private func loaded(_ load: Double, exercise: LiveExercise) -> some View {
        let result = result(for: load)
        if typeSize.isAccessibilitySize {
            // The load above, the two buttons below: the value keeps the full width.
            VStack(spacing: 12) {
                loadText(load, exercise: exercise)
                HStack(spacing: 12) {
                    minusButton(load, exercise: exercise)
                    Spacer()
                    plusButton(load, exercise: exercise)
                }
            }
        } else {
            HStack(alignment: .center, spacing: 12) {
                minusButton(load, exercise: exercise)
                loadText(load, exercise: exercise)
                plusButton(load, exercise: exercise)
            }
        }
        switch result {
        case .exact(let loading):
            PlateBarDiagram(perSide: loading.perSide)
                .frame(height: 120)
            Text(Self.perSideText(loading))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
                .accessibilityLabel(Self.perSideSpokenText(loading))
        case .approximate(let lower, let upper):
            PlateBarDiagram(perSide: (lower ?? upper)?.perSide ?? [])
                .frame(height: 120)
            Text(String(localized: "Pas possible exactement avec tes disques. Les charges les plus proches :", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
            HStack(spacing: 8) {
                ForEach([lower, upper].compactMap { $0 }, id: \.totalKg) { choice in
                    Button(PulseUnits.current.weight(choice.totalKg, maxFractionDigits: 2)) {
                        Task { await apply(choice.totalKg, exercise: exercise) }
                    }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityLabel(Self.choiceSpokenText(choice))
                }
            }
        }
        Text(String(localized: "La charge s'applique aux séries restantes de l'exercice.", bundle: .module))
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
    }

    private func loadText(_ load: Double, exercise: LiveExercise) -> some View {
        Text(verbatim: PulseUnits.current.weight(load, maxFractionDigits: 2))
            .font(PulseFont.score(size: scoreSize))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .pulseNumericTransition(value: load)
            .pulseAnimation(.snappy, value: load)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(Self.loadSpokenText(load))
            // VoiceOver's « ajuster » gesture does ±2.5 kg (±5 lb), like the − and + buttons.
            .modifier(AdjustableValue { up in Task { await apply(Self.stepped(load, sign: up ? 1 : -1), exercise: exercise) } })
    }

    private func minusButton(_ load: Double, exercise: LiveExercise) -> some View {
        stepButton(systemImage: "minus", label: Self.stepSpokenText(sign: -1)) {
            Task { await apply(Self.stepped(load, sign: -1), exercise: exercise) }
        }
    }

    private func plusButton(_ load: Double, exercise: LiveExercise) -> some View {
        stepButton(systemImage: "plus", label: Self.stepSpokenText(sign: 1)) {
            Task { await apply(Self.stepped(load, sign: 1), exercise: exercise) }
        }
    }

    private func stepButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            IconChip(systemName: systemImage, size: LiveSetRow.targetHeight)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }

    /// « Par côté : 25 kilos, 15 kilos et 1,25 kilo »; « Barre seule ».
    nonisolated static func perSideSpokenText(_ loading: PlateLoading) -> String {
        guard let plates = spokenPlates(loading) else { return String(localized: "Barre seule", bundle: .module) }
        return String(localized: "Par côté : \(plates)", bundle: .module)
    }

    /// « Appliquer 90 kilos, par côté 25 kilos et 10 kilos »: a feasible load choice.
    nonisolated static func choiceSpokenText(_ loading: PlateLoading) -> String {
        let total = PulseSpoken.kilos(loading.totalKg)
        guard let plates = spokenPlates(loading) else {
            return String(localized: "Appliquer \(total), barre seule", bundle: .module)
        }
        return String(localized: "Appliquer \(total), par côté \(plates)", bundle: .module)
    }

    /// « Charge 62,5 kilos ».
    nonisolated static func loadSpokenText(_ load: Double) -> String {
        String(localized: "Charge \(PulseSpoken.kilos(load))", bundle: .module)
    }

    /// Said after ±2.5 kg (±5 lb) or a choice: « 70 kilos. Par côté : 20 kilos et 5 kilos »;
    /// « 71 kilos. Pas possible exactement avec tes disques ».
    nonisolated static func loadAnnouncement(load: Double, result: PlateResult) -> String {
        let total = PulseSpoken.kilos(load)
        switch result {
        case .exact(let loading):
            return String(localized: "\(total). \(perSideSpokenText(loading))", bundle: .module)
        case .approximate:
            return String(localized: "\(total). Pas possible exactement avec tes disques", bundle: .module)
        }
    }

    /// « 2,5 kilos »: a bar or plate pill.
    nonisolated static func plateSpokenText(_ kg: Double) -> String {
        PulseSpoken.kilos(kg)
    }

    /// « 25 kilos, 15 kilos et 1,25 kilo »; `nil` for the bar alone.
    private nonisolated static func spokenPlates(_ loading: PlateLoading) -> String? {
        let plates = loading.perSide.map { PulseSpoken.kilos($0) }
        guard let last = plates.last else { return nil }
        guard plates.count > 1 else { return last }
        let head = plates.dropLast().joined(separator: ", ")
        return String(localized: "\(head) et \(last)", bundle: .module)
    }

    // MARK: Bar and plates

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            PulseSectionHeader(String(localized: "Barre et disques", bundle: .module))
            Text(String(localized: "Barre", bundle: .module)).pulseEyebrow()
            ChoicePills(options: BarType.allCases.map { ($0, Self.barLabel($0, setup: setup)) }, selection: $bar,
                        groupLabel: String(localized: "Barre", bundle: .module), spokenLabel: { Self.barSpokenLabel($0, setup: setup) })
            Text(String(localized: "Retenue pour cet exercice. Le poids de chaque barre se règle dans les Paramètres.",
                        bundle: .module))
                .font(.caption)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text(String(localized: "Disques disponibles", bundle: .module)).pulseEyebrow()
            MultiChoicePills(options: Self.plateChoices(selected: plates).map { ($0, Self.kilos($0)) }, selection: $plates,
                             groupLabel: String(localized: "Disques disponibles", bundle: .module),
                             spokenLabel: { Self.plateSpokenText($0) })
            if let message = saveFailureMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
            }
        }
        .pulseAnnounceError(saveFailureMessage)
        .onChange(of: bar) { saveBar() }
        .onChange(of: plates) { savePlates() }
    }

    private var saveFailureMessage: String? {
        saveFailed ? String(localized: "Pulse n'a pas pu enregistrer ta barre et tes disques.", bundle: .module) : nil
    }

    /// « 2,5 kg », « 45 lb »: a plate pill (in kilos), in the displayed unit.
    private static func kilos(_ value: Double) -> String {
        PulseUnits.current.weight(value, maxFractionDigits: 2)
    }

    private func load() async {
        guard !hasLoaded, let exercise,
              let current = try? await model.environment.service.barSetup(for: exercise.exercise) else {
            return
        }
        setup = current
        bar = current.bar
        plates = Set(current.platesKg)
        hasLoaded = true
    }

    /// Saves the bar only if the user changes it: opening the calculator rewrites nothing.
    private func saveBar() {
        guard hasLoaded, let exercise, let bar = Self.barToSave(bar, setup: setup) else { return }
        let reference = exercise.exercise
        Task {
            do {
                try await model.environment.service.saveBarType(bar, for: reference)
                setup?.bar = bar
                saveFailed = false
            } catch {
                saveFailed = true
            }
        }
    }

    private func savePlates() {
        guard hasLoaded else { return }
        let plates = Array(plates)
        Task {
            do {
                try await model.environment.service.savePlates(plates)
                saveFailed = false
            } catch {
                saveFailed = true
            }
        }
    }
}

extension PlateCalculatorSheet {
    /// The bar to save: the chosen one, if it differs from the one read or last saved; `nil` otherwise.
    static func barToSave(_ bar: BarType?, setup: BarSetup?) -> BarType? {
        guard let bar, let setup, bar != setup.bar else { return nil }
        return bar
    }

    /// « EZ · 10 kg », « EZ · 25 lb »: a bar chip, at its set weight.
    static func barLabel(_ type: BarType, setup: BarSetup?, units: PulseUnits = .current) -> String {
        let weight = setup?.weight(of: type) ?? type.defaultWeightKg
        return String(localized: "\(type.localizedName) · \(units.weight(weight, maxFractionDigits: 2))", bundle: .module)
    }

    /// « Barre EZ, 10 kilos »; « Barre EZ, 25 livres » in pounds.
    static func barSpokenLabel(_ type: BarType, setup: BarSetup?) -> String {
        let weight = setup?.weight(of: type) ?? type.defaultWeightKg
        let name = type.spokenName.prefix(1).uppercased() + type.spokenName.dropFirst()
        return String(localized: "\(name), \(PulseSpoken.kilos(weight))", bundle: .module)
    }

    // MARK: Displayed unit

    /// The ± step, in the displayed unit: 2.5 kg or 5 lb.
    nonisolated static func step(units: PulseUnits = .current) -> Double {
        units.weightUnit == .kg ? 2.5 : 5
    }

    /// The load (in kilos) after a ± step, counted in the displayed unit: 135 lb + 5 lb make 140 lb, stored in kilos.
    nonisolated static func stepped(_ loadKg: Double, sign: Int, units: PulseUnits = .current) -> Double {
        let next = max(0, units.editableWeight(kilograms: loadKg) + Double(sign) * step(units: units))
        return units.kilograms(displayed: next)
    }

    /// « Moins 2,5 kilos », « Plus 5 livres »: the ± buttons.
    nonisolated static func stepSpokenText(sign: Int, units: PulseUnits = .current) -> String {
        let amount = PulseSpoken.displayedWeight(step(units: units), units: units)
        return sign < 0 ? String(localized: "Moins \(amount)", bundle: .module)
            : String(localized: "Plus \(amount)", bundle: .module)
    }

    /// The plates offered, in kilos (round pounds converted from pounds), with the ones already chosen outside the list, so
    /// they stay visible and can be unchecked.
    nonisolated static func plateChoices(selected: Set<Double> = [], units: PulseUnits = .current) -> [Double] {
        let choices = switch units.weightUnit {
        case .kg: kilogramPlateChoices
        case .lb: poundPlateChoices.map { units.kilograms(displayed: $0) }
        }
        return (choices + selected.filter { !choices.contains($0) }).sorted(by: >)
    }

    /// « Par côté : 25 + 15 kg », « Par côté : 45 + 10 lb »; « Barre seule ».
    nonisolated static func perSideText(_ loading: PlateLoading, units: PulseUnits = .current) -> String {
        guard !loading.perSide.isEmpty else { return String(localized: "Barre seule", bundle: .module) }
        let plates = loading.perSide.map { units.weightNumber($0, maxFractionDigits: 2) }.joined(separator: " + ")
        return String(localized: "Par côté : \(plates) \(units.weightSymbol)", bundle: .module)
    }
}
