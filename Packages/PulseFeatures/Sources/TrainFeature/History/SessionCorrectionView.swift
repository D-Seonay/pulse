import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The « Modifier » sheet of a session detail screen (spec M6 §8): times, overall RPE and note, then for each exercise its non-warm-up
/// sets (load, reps or time held, RPE). « Retirer » or a swipe removes a set. A failed save is shown in the sheet, which stays open;
/// with changes, closing it (« Annuler » or a swipe) asks for confirmation.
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
            // By sets, not by name: two exercises with the same name (a custom exercise with the same name) stay distinct (#208).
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
        // A swipe down does not throw away the edits in progress: « Annuler » asks first.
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
        // Reset before each attempt: a repeated failure changes the state again and is announced.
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

/// A corrected set: load and reps, or time held for a timed set; its RPE. Fields side by side stack
/// one under the other at accessibility sizes.
private struct SetCorrectionRow: View {
    let number: Int
    @Binding var correction: SetCorrection
    /// « Retirer », visible in the set header (issue #330).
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
                // The load is corrected in the displayed unit; it stays stored in kilos. A cardio set has no load.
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
                        // The distance is corrected in kilometers or miles; it stays stored in meters.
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

    /// A numeric field: the visible unit stays on screen, VoiceOver reads the spoken name of the field (« Charge de la série 2, en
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

/// An RPE chosen from `values`, or none: from 6 to 10 in half points for a set, as during the session
/// (`RoutineRules.rpe`); from 1 to 10 for the overall effort, as in the recap (`RoutineRules.overallRPE`). A saved value outside
/// the list (old scale, import) is still offered as is. `shortTitle` is the visible label when `title` is
/// longer than the space allows (« RPE » for « RPE de la série 2 »).
struct RPEPicker: View {
    /// The RPE of a set.
    static let setValues: [Double] = stride(from: RoutineRules.rpe.lowerBound, through: RoutineRules.rpe.upperBound,
                                            by: RoutineRules.rpeStep).map { $0 }
    /// The overall effort of a session.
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

    /// The values offered: `values`, plus `current` if it is not one of them, so the saved choice is displayed.
    nonisolated static func options(_ values: [Double], keeping current: Double?) -> [Double] {
        guard let current, !values.contains(current) else { return values }
        return (values + [current]).sorted()
    }
}
