import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La feuille « Modifier » du détail d'une séance (spec M6 §8) : horaires, RPE global et note, puis pour chaque exercice ses séries hors
/// échauffement (charge, répétitions ou durée tenue, RPE). « Retirer » ou un balayage retire une série. Un enregistrement raté s'affiche
/// dans la feuille, qui reste ouverte ; avec des modifications, la fermer (« Annuler » ou balayage) demande confirmation.
struct SessionCorrectionView: View {
    let blocks: [(name: String, setIDs: [UUID])]
    /// Why the start and end cannot be saved, or `nil` (`SessionDetailModel.timesProblem(of:)`).
    let validate: (SessionCorrection) -> String?
    let onSave: (SessionCorrection) async -> Bool
    @State private var original: SessionCorrection
    @State private var correction: SessionCorrection
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var dismiss

    init(correction: SessionCorrection, blocks: [(name: String, setIDs: [UUID])],
         validate: @escaping (SessionCorrection) -> String?, onSave: @escaping (SessionCorrection) async -> Bool) {
        _original = State(initialValue: correction)
        _correction = State(initialValue: correction)
        self.blocks = blocks
        self.validate = validate
        self.onSave = onSave
    }

    private var timesProblem: String? {
        validate(correction)
    }

    private var hasChanges: Bool {
        correction != original
    }

    private var errorMessage: String? {
        saveFailed ? String(localized: "Pulse n'a pas pu enregistrer tes corrections.", bundle: .module) : nil
    }

    var body: some View {
        Form {
            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                .listRowBackground(PulsePalette.surface)
            }
            SessionTimesSection(correction: $correction, problem: timesProblem)
            Section {
                RPEPicker(title: String(localized: "RPE de la séance", bundle: .module), values: RPEPicker.sessionValues,
                          value: $correction.overallRPE)
                TextField(String(localized: "Note", bundle: .module), text: $correction.note, axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                Text(String(localized: "Ressenti", bundle: .module))
            }
            .listRowBackground(PulsePalette.surface)
            // Par les séries, pas par le nom : deux exercices de même nom (un exercice perso homonyme) restent distincts (#208).
            ForEach(blocks, id: \.setIDs) { block in
                let indices = block.setIDs.compactMap { id in visibleIndex(of: id) }
                if !indices.isEmpty {
                    Section {
                        ForEach(Array(indices.enumerated()), id: \.element) { position, index in
                            SetCorrectionRow(number: position + 1, correction: $correction.sets[index],
                                             onRemove: { correction.removedSetIDs.insert(correction.sets[index].id) })
                                .swipeActions {
                                    Button(role: .destructive) {
                                        correction.removedSetIDs.insert(correction.sets[index].id)
                                    } label: {
                                        Label(String(localized: "Retirer", bundle: .module), systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text(block.name)
                    }
                    .listRowBackground(PulsePalette.surface)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(PulsePalette.background)
        .navigationTitle(String(localized: "Modifier la séance", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module), action: cancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer", bundle: .module)) { Task { await save() } }
                    .disabled(isSaving || timesProblem != nil)
                    .accessibilityIdentifier(TrainIdentifiers.sessionCorrectionSave)
            }
        }
        // Un balayage vers le bas ne jette pas les corrections en cours : « Annuler » demande d'abord.
        .interactiveDismissDisabled(hasChanges || isSaving)
        .confirmationDialog(String(localized: "Abandonner les modifications ?", bundle: .module), isPresented: $confirmsDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { dismiss() }
            Button(String(localized: "Continuer à modifier", bundle: .module), role: .cancel) {}
        }
        .pulseAnnounceError(errorMessage)
    }

    private func cancel() {
        if hasChanges {
            confirmsDiscard = true
        } else {
            dismiss()
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        // Remis à zéro avant chaque essai : un échec répété change de nouveau l'état et est annoncé.
        saveFailed = false
        if await onSave(correction) {
            dismiss()
        } else {
            saveFailed = true
        }
    }

    private func visibleIndex(of id: UUID) -> Int? {
        guard !correction.removedSetIDs.contains(id) else { return nil }
        return correction.sets.firstIndex { $0.id == id }
    }
}

/// Start and end of the session, with the duration they give. A forgotten stop is fixed with « Fin », a late start with
/// « Début ». `problem` shows under the section and blocks saving.
private struct SessionTimesSection: View {
    @Binding var correction: SessionCorrection
    let problem: String?

    private var minutes: Int? {
        let seconds = correction.endedAt.timeIntervalSince(correction.startedAt)
        return seconds > 0 ? Int((seconds / 60).rounded()) : nil
    }

    var body: some View {
        Section {
            DatePicker(String(localized: "Début", bundle: .module), selection: $correction.startedAt, in: ...Date.now,
                       displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(TrainIdentifiers.sessionCorrectionStart)
            DatePicker(String(localized: "Fin", bundle: .module), selection: $correction.endedAt, in: ...Date.now,
                       displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier(TrainIdentifiers.sessionCorrectionEnd)
            LabeledContent(String(localized: "Durée", bundle: .module)) {
                Text(minutes.map { PulseFormat.duration(minutes: $0) } ?? String(localized: "—", bundle: .module))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Durée", bundle: .module))
            .accessibilityValue(minutes.map { PulseSpoken.duration(seconds: $0 * 60) } ?? String(localized: "Aucune", bundle: .module))
        } header: {
            Text(String(localized: "Horaires", bundle: .module))
        } footer: {
            if let problem {
                Text(problem)
                    .foregroundStyle(PulsePalette.bad)
            }
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// Une série corrigée : charge et répétitions, ou durée tenue pour une série minutée ; son RPE. Les champs côte à côte passent
/// l'un sous l'autre aux tailles d'accessibilité.
private struct SetCorrectionRow: View {
    let number: Int
    @Binding var correction: SetCorrection
    /// « Retirer », visible dans l'en-tête de la série (issue #330).
    let onRemove: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(String(localized: "Série \(number)", bundle: .module))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                SetRemoveButton(number: number, action: onRemove)
            }
            layout {
                let units = PulseUnits.current
                // La charge se corrige dans l'unité affichée ; elle reste stockée en kilos. Une série de cardio n'a pas de charge.
                if !correction.tracksDistance {
                    field(units.weightSymbol, spoken: TrainText.correctionFieldLabel(.weight, setNumber: number),
                          value: TrainUnits.weightBinding($correction.weightKg, units: units),
                          format: TrainUnits.weightFormat(units: units))
                        .pulseNumericKeyboard()
                }
                if correction.durationSeconds != nil && correction.reps == nil {
                    field(String(localized: "s", bundle: .module),
                          spoken: TrainText.correctionFieldLabel(.duration, setNumber: number),
                          value: $correction.durationSeconds, format: .number)
                        .pulseNumericKeyboard()
                    if correction.tracksDistance {
                        // La distance se corrige en kilomètres ou en miles ; elle reste stockée en mètres.
                        field(units.distanceSymbol, spoken: TrainText.correctionFieldLabel(.distance, setNumber: number),
                              value: distanceBinding(units: units), format: .number.precision(.fractionLength(0...2)))
                            .pulseNumericKeyboard()
                    }
                } else {
                    field(String(localized: "rép.", bundle: .module),
                          spoken: TrainText.correctionFieldLabel(.reps, setNumber: number),
                          value: $correction.reps, format: .number)
                        .pulseNumericKeyboard()
                }
            }
            RPEPicker(title: String(localized: "RPE de la série \(number)", bundle: .module),
                      shortTitle: String(localized: "RPE", bundle: .module), values: RPEPicker.setValues, value: $correction.rpe)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }

    private func distanceBinding(units: PulseUnits) -> Binding<Double?> {
        Binding(get: { correction.distanceMeters.map { (units.displayedDistance(meters: $0) * 100).rounded() / 100 } },
                set: { correction.distanceMeters = $0.map { units.meters(displayed: $0) } })
    }

    /// Un champ numérique : l'unité visible reste à l'écran, VoiceOver lit le nom parlé du champ (« Charge de la série 2, en
    /// kilos »).
    private func field<Value, Format: ParseableFormatStyle>(_ unit: String, spoken: String, value: Binding<Value?>, format: Format)
        -> some View where Format.FormatInput == Value, Format.FormatOutput == String {
        HStack(spacing: 4) {
            TextField(unit, value: value, format: format)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .accessibilityLabel(spoken)
            Text(unit)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(PulsePalette.surface2, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny))
    }
}

/// Un RPE choisi parmi `values`, ou aucun : de 6 à 10 par demi-point pour une série, comme pendant la séance
/// (`RoutineRules.rpe`) ; de 1 à 10 pour l'effort global, comme le récap (`RoutineRules.overallRPE`). Une valeur enregistrée hors
/// de la liste (ancienne échelle, import) reste proposée telle quelle. `shortTitle` est l'intitulé visible quand `title` est
/// plus long que la place n'en laisse (« RPE » pour « RPE de la série 2 »).
struct RPEPicker: View {
    /// Le RPE d'une série.
    static let setValues: [Double] = stride(from: RoutineRules.rpe.lowerBound, through: RoutineRules.rpe.upperBound,
                                            by: RoutineRules.rpeStep).map { $0 }
    /// L'effort global d'une séance.
    static let sessionValues: [Double] = RoutineRules.overallRPE.map { Double($0) }

    let title: String
    var shortTitle: String?
    let values: [Double]
    @Binding var value: Double?

    var body: some View {
        Picker(selection: $value) {
            Text(String(localized: "—", bundle: .module))
                .accessibilityLabel(String(localized: "Aucun", bundle: .module))
                .tag(Double?.none)
            ForEach(Self.options(values, keeping: value), id: \.self) { rpe in
                Text(PulseFormat.decimal(rpe, maxFractionDigits: 1)).tag(Double?.some(rpe))
            }
        } label: {
            Text(shortTitle ?? title)
        }
        .accessibilityLabel(title)
        .accessibilityValue(value.map { PulseFormat.decimal($0, maxFractionDigits: 1) } ?? String(localized: "Aucun", bundle: .module))
    }

    /// Les valeurs proposées : `values`, plus `current` s'il n'en fait pas partie, pour que le choix enregistré s'affiche.
    nonisolated static func options(_ values: [Double], keeping current: Double?) -> [Double] {
        guard let current, !values.contains(current) else { return values }
        return (values + [current]).sorted()
    }
}
