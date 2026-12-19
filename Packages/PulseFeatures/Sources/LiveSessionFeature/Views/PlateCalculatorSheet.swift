import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// Le calculateur de disques (spec M4 §19.2) : la charge de la série en cours, la barre chargée et les disques par côté. Sur une
/// charge impossible, les deux charges faisables les plus proches, qu'un toucher applique. ±2,5 kg (±5 lb en livres) change les
/// séries de travail restantes de l'exercice. Tout se calcule dans l'unité affichée, pour que des disques en livres tombent
/// juste ; les charges restent stockées en kilos. En bas, des puces changent la barre de l'exercice (retenue pour lui, issue
/// #153) et les disques disponibles s'enregistrent dans le profil ; le poids de chaque barre se règle dans les Paramètres.
struct PlateCalculatorSheet: View {
    /// Les disques proposés, dans l'unité affichée : en kilos, puis en livres.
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
        // Comme l'écran en direct et sa bibliothèque : la séance reste noire (spec M4 §14.2).
        .preferredColorScheme(.dark)
    }

    // MARK: Charge

    private var exercise: LiveExercise? {
        model.session.exercises.first { $0.id == exerciseID }
    }

    /// La charge de la première série de travail pas encore validée ; à défaut, celle de la dernière série.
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

    /// Le poids de la barre choisie ; 20 kg tant que rien n'est lu.
    private var barKg: Double {
        guard let setup else { return BarType.olympic.defaultWeightKg }
        return setup.weight(of: bar ?? setup.bar)
    }

    /// Applique une charge aux séries restantes, puis dit la nouvelle charge et ses disques.
    private func apply(_ load: Double, exercise: LiveExercise) async {
        await model.setRemainingLoad(load, exercise: exercise.id)
        guard let updated = self.exercise, let current = currentLoad(of: updated) else { return }
        PulseAnnouncement.post(Self.loadAnnouncement(load: current, result: result(for: current)))
    }

    @ViewBuilder
    private func loaded(_ load: Double, exercise: LiveExercise) -> some View {
        let result = result(for: load)
        if typeSize.isAccessibilitySize {
            // La charge au-dessus, les deux boutons dessous : la valeur garde toute la largeur.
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
            // Le geste « ajuster » de VoiceOver fait ±2,5 kg (±5 lb), comme les boutons − et +.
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

    /// « Par côté : 25 kilos, 15 kilos et 1,25 kilo » ; « Barre seule ».
    nonisolated static func perSideSpokenText(_ loading: PlateLoading) -> String {
        guard let plates = spokenPlates(loading) else { return String(localized: "Barre seule", bundle: .module) }
        return String(localized: "Par côté : \(plates)", bundle: .module)
    }

    /// « Appliquer 90 kilos, par côté 25 kilos et 10 kilos » : un choix de charge faisable.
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

    /// Dit après ±2,5 kg (±5 lb) ou un choix : « 70 kilos. Par côté : 20 kilos et 5 kilos » ; « 71 kilos. Pas possible exactement avec
    /// tes disques ».
    nonisolated static func loadAnnouncement(load: Double, result: PlateResult) -> String {
        let total = PulseSpoken.kilos(load)
        switch result {
        case .exact(let loading):
            return String(localized: "\(total). \(perSideSpokenText(loading))", bundle: .module)
        case .approximate:
            return String(localized: "\(total). Pas possible exactement avec tes disques", bundle: .module)
        }
    }

    /// « 2,5 kilos » : une pilule de barre ou de disque.
    nonisolated static func plateSpokenText(_ kg: Double) -> String {
        PulseSpoken.kilos(kg)
    }

    /// « 25 kilos, 15 kilos et 1,25 kilo » ; `nil` pour la barre seule.
    private nonisolated static func spokenPlates(_ loading: PlateLoading) -> String? {
        let plates = loading.perSide.map { PulseSpoken.kilos($0) }
        guard let last = plates.last else { return nil }
        guard plates.count > 1 else { return last }
        let head = plates.dropLast().joined(separator: ", ")
        return String(localized: "\(head) et \(last)", bundle: .module)
    }

    // MARK: Barre et disques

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

    /// « 2,5 kg », « 45 lb » : une pilule de disque (en kilos), dans l'unité affichée.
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

    /// N'enregistre la barre que si l'utilisateur en change : l'ouverture du calculateur ne réécrit rien.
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
    /// La barre à enregistrer : celle choisie, si elle diffère de celle lue ou enregistrée en dernier ; `nil` sinon.
    static func barToSave(_ bar: BarType?, setup: BarSetup?) -> BarType? {
        guard let bar, let setup, bar != setup.bar else { return nil }
        return bar
    }

    /// « EZ · 10 kg », « EZ · 25 lb » : une puce de barre, à son poids réglé.
    static func barLabel(_ type: BarType, setup: BarSetup?, units: PulseUnits = .current) -> String {
        let weight = setup?.weight(of: type) ?? type.defaultWeightKg
        return String(localized: "\(type.localizedName) · \(units.weight(weight, maxFractionDigits: 2))", bundle: .module)
    }

    /// « Barre EZ, 10 kilos » ; « Barre EZ, 25 livres » en livres.
    static func barSpokenLabel(_ type: BarType, setup: BarSetup?) -> String {
        let weight = setup?.weight(of: type) ?? type.defaultWeightKg
        let name = type.spokenName.prefix(1).uppercased() + type.spokenName.dropFirst()
        return String(localized: "\(name), \(PulseSpoken.kilos(weight))", bundle: .module)
    }

    // MARK: Unité affichée

    /// Le pas de ±, dans l'unité affichée : 2,5 kg ou 5 lb.
    nonisolated static func step(units: PulseUnits = .current) -> Double {
        units.weightUnit == .kg ? 2.5 : 5
    }

    /// La charge (en kilos) après un pas de ±, comptée dans l'unité affichée : 135 lb + 5 lb font 140 lb, stockées en kilos.
    nonisolated static func stepped(_ loadKg: Double, sign: Int, units: PulseUnits = .current) -> Double {
        let next = max(0, units.editableWeight(kilograms: loadKg) + Double(sign) * step(units: units))
        return units.kilograms(displayed: next)
    }

    /// « Moins 2,5 kilos », « Plus 5 livres » : les boutons de ±.
    nonisolated static func stepSpokenText(sign: Int, units: PulseUnits = .current) -> String {
        let amount = PulseSpoken.displayedWeight(step(units: units), units: units)
        return sign < 0 ? String(localized: "Moins \(amount)", bundle: .module)
            : String(localized: "Plus \(amount)", bundle: .module)
    }

    /// Les disques proposés, en kilos (des livres rondes converties en livres), avec ceux déjà choisis hors de la liste, pour
    /// qu'ils restent visibles et décochables.
    nonisolated static func plateChoices(selected: Set<Double> = [], units: PulseUnits = .current) -> [Double] {
        let choices = switch units.weightUnit {
        case .kg: kilogramPlateChoices
        case .lb: poundPlateChoices.map { units.kilograms(displayed: $0) }
        }
        return (choices + selected.filter { !choices.contains($0) }).sorted(by: >)
    }

    /// « Par côté : 25 + 15 kg », « Par côté : 45 + 10 lb » ; « Barre seule ».
    nonisolated static func perSideText(_ loading: PlateLoading, units: PulseUnits = .current) -> String {
        guard !loading.perSide.isEmpty else { return String(localized: "Barre seule", bundle: .module) }
        let plates = loading.perSide.map { units.weightNumber($0, maxFractionDigits: 2) }.joined(separator: " + ")
        return String(localized: "Par côté : \(plates) \(units.weightSymbol)", bundle: .module)
    }
}
